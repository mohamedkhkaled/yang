const GAMES = ["Memory", "XO", "Hangman", "Mastermind", "Connect 4"];
const CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const FIREBASE_PROJECT = "yang-5bf53";
let jwksCache = null;
let jwksExpiry = 0;

function json(data, status = 200) {
  return new Response(JSON.stringify(data), { status, headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store", "access-control-allow-origin": "*", "access-control-allow-headers": "authorization,content-type", "access-control-allow-methods": "GET,POST,OPTIONS" } });
}
function fail(message, status = 400) { return json({ error: message }, status); }
function b64url(s) { return atob(s.replace(/-/g, "+").replace(/_/g, "/") + "=".repeat((4 - s.length % 4) % 4)); }
async function getKeys() {
  if (jwksCache && Date.now() < jwksExpiry) return jwksCache;
  const response = await fetch("https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com");
  if (!response.ok) throw new Error("Could not retrieve Firebase signing keys.");
  jwksCache = await response.json();
  jwksExpiry = Date.now() + 3600_000;
  return jwksCache;
}
async function authenticate(request) {
  const header = request.headers.get("authorization") || "";
  const token = header.startsWith("Bearer ") ? header.slice(7) : "";
  if (!token) throw new Error("Sign in first.");
  const parts = token.split(".");
  if (parts.length !== 3) throw new Error("Invalid login token.");
  const head = JSON.parse(b64url(parts[0]));
  const claims = JSON.parse(b64url(parts[1]));
  if (head.alg !== "RS256" || typeof head.kid !== "string") throw new Error("Invalid login token.");
  const keys = await getKeys();
  const jwk = keys.keys.find(k => k.kid === head.kid && k.kty === "RSA");
  if (!jwk) throw new Error("Invalid login signing key.");
  const key = await crypto.subtle.importKey("jwk", jwk, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["verify"]);
  const data = new TextEncoder().encode(parts[0] + "." + parts[1]);
  const signature = Uint8Array.from(b64url(parts[2]), c => c.charCodeAt(0));
  const valid = await crypto.subtle.verify("RSASSA-PKCS1-v1_5", key, signature, data);
  const now = Math.floor(Date.now() / 1000);
  if (!valid || claims.aud !== FIREBASE_PROJECT || claims.iss !== "https://securetoken.google.com/" + FIREBASE_PROJECT ||
      typeof claims.sub !== "string" || claims.sub.length > 128 || !claims.exp || claims.exp <= now || !claims.iat || claims.iat > now + 60 ||
      claims.auth_time > now + 60) throw new Error("Your login session is invalid. Sign in again.");
  return claims.sub;
}
function randomInt(max) { const a = new Uint32Array(1); crypto.getRandomValues(a); return a[0] % max; }
function code() { return Array.from({length:6}, () => CODE_CHARS[randomInt(CODE_CHARS.length)]).join(""); }
function shuffle(a) { a=[...a]; for(let i=a.length-1;i>0;i--){const j=randomInt(i+1);[a[i],a[j]]=[a[j],a[i]];} return a; }
function validateImages(value) {
  if (!Array.isArray(value) || value.length < 2 || value.length > 12) throw new Error("Choose between 2 and 12 Memory images.");
  const urls = value.map(v => {
    let u; try { u = new URL(v); } catch { throw new Error("Invalid Memory image URL."); }
    if (u.protocol !== "https:" || u.hostname !== "res.cloudinary.com" || !/^\/[^/]+\/image\/upload\//.test(u.pathname)) throw new Error("Memory images must be hosted on Cloudinary.");
    return u.toString();
  });
  if (new Set(urls).size !== urls.length) throw new Error("Choose different images.");
  return urls;
}
function initial(game, uid, images) {
  const secret = {};
  let state = { winner: "" };
  if (game === "XO") state.board = Array(9).fill("");
  if (game === "Connect 4") state.board = Array(42).fill("");
  if (game === "Memory") {
    secret.deck = shuffle(Array.from({length:images.length}, (_,i)=>[i,i]).flat());
    state = { imageUrls:images, open:[], matched:[], revealed:{}, scores:{[uid]:0}, winner:"", mismatchAt:0 };
  }
  if (game === "Hangman") {
    secret.word = ["PLANET","PURPLE","GARDEN","PUZZLE","FRIEND","GALAXY"][randomInt(6)];
    state = { guessed:[], wrong:0, masked:"_".repeat(secret.word.length), winner:"" };
  }
  if (game === "Mastermind") {
    secret.code = Array.from({length:4},()=>randomInt(6));
    state = { guesses:[], winner:"" };
  }
  return { state, secret };
}
function xoWinner(b) {
  const lines=[[0,1,2],[3,4,5],[6,7,8],[0,3,6],[1,4,7],[2,5,8],[0,4,8],[2,4,6]];
  for(const [a,c,d] of lines) if(b[a] && b[a]===b[c] && b[c]===b[d]) return b[a];
  return b.every(Boolean) ? "Draw" : "";
}
function connectWinner(b,row,col,mark) {
  for(const [dr,dc] of [[0,1],[1,0],[1,1],[1,-1]]) {
    let count=1;
    for(const sign of [-1,1]) { let r=row+dr*sign,c=col+dc*sign; while(r>=0&&r<6&&c>=0&&c<7&&b[r*7+c]===mark){count++;r+=dr*sign;c+=dc*sign;} }
    if(count>=4) return mark;
  }
  return b.every(Boolean) ? "Draw" : "";
}
async function roomFor(db, roomCode) {
  return await db.prepare("SELECT * FROM rooms WHERE code=?").bind(roomCode).first();
}
function publicRoom(row, uid) {
  const players = JSON.parse(row.players);
  const state = JSON.parse(row.public_state);
  if (!players[uid]) throw new Error("You are not a member of this room.");
  if (row.game === "Memory" && state.mismatchAt && Date.now() - state.mismatchAt >= 1100) {
    state.open = []; state.revealed = {}; state.mismatchAt = 0;
  }
  return { game:row.game, players, turn:row.turn, status:row.status, publicState:state };
}
async function createRoom(request, env, uid) {
  const body = await request.json();
  const game = body.game;
  if (!GAMES.includes(game)) return fail("Unknown game.");
  const images = game === "Memory" ? validateImages(body.imageUrls) : [];
  await env.DB.prepare("DELETE FROM rooms WHERE created_at < ?").bind(Date.now() - 24 * 60 * 60 * 1000).run();
  const {state,secret} = initial(game,uid,images);
  for(let i=0;i<8;i++) {
    const c=code(), now=Date.now();
    try {
      await env.DB.prepare("INSERT INTO rooms (code,game,players,turn,status,public_state,private_state,created_at,updated_at,version) VALUES (?,?,?,?,?,?,?,?,?,0)")
        .bind(c,game,JSON.stringify({[uid]:"Player 1"}),uid,"waiting",JSON.stringify(state),JSON.stringify(secret),now,now).run();
      return json({code:c});
    } catch(e) {
      if (i===7) throw e;
    }
  }
  return fail("Could not create a room.",500);
}
async function joinRoom(roomCode, env, uid) {
  if (!/^[A-HJ-NP-Z2-9]{6}$/.test(roomCode)) return fail("Invalid room code.");
  const row=await roomFor(env.DB,roomCode);
  if(!row) return fail("Room not found.",404);
  const players=JSON.parse(row.players);
  if(players[uid]) return json({code:roomCode});
  if(row.status!=="waiting" || Object.keys(players).length!==1) return fail("Room is full or already started.",409);
  players[uid]="Player 2";
  const result=await env.DB.prepare("UPDATE rooms SET players=?,status='playing',updated_at=?,version=version+1 WHERE code=? AND status='waiting' AND version=?")
    .bind(JSON.stringify(players),Date.now(),roomCode,row.version).run();
  if(!result.meta.changes) return fail("Room changed. Please try again.",409);
  return json({code:roomCode});
}
async function submitMove(roomCode, request, env, uid) {
  const body=await request.json(), action=body.action, value=body.value;
  const row=await roomFor(env.DB,roomCode);
  if(!row) return fail("Room not found.",404);
  const players=JSON.parse(row.players);
  if(!players[uid] || row.status!=="playing") return fail("You are not an active player.",403);
  if(row.turn!==uid) return fail("It is not your turn.",409);
  const state=JSON.parse(row.public_state), secret=JSON.parse(row.private_state);
  const other=Object.keys(players).find(p=>p!==uid);
  let nextTurn=other, finished=false;
  const reject=(m)=>{throw new Error(m);};
  if(gameIs(row.game,"XO")) {
    const i=value;
    if(action!=="place"||!Number.isInteger(i)||i<0||i>8||state.winner) reject("Invalid square.");
    if(state.board[i]!=="") reject("That square is occupied.");
    state.board[i]=players[uid]==="Player 1"?"X":"O";
    state.winner=xoWinner(state.board); finished=!!state.winner;
  } else if(row.game==="Connect 4") {
    const col=value;
    if(action!=="drop"||!Number.isInteger(col)||col<0||col>6||state.winner) reject("Invalid column.");
    let r=-1; for(let x=5;x>=0;x--) if(state.board[x*7+col]===""){r=x;break;}
    if(r<0) reject("That column is full.");
    const mark=players[uid]==="Player 1"?"X":"O";
    state.board[r*7+col]=mark; state.winner=connectWinner(state.board,r,col,mark); finished=!!state.winner;
  } else if(row.game==="Hangman") {
    if(action!=="letter"||typeof value!=="string"||!/^[A-Z]$/.test(value)||state.winner) reject("Invalid letter.");
    if(state.guessed.includes(value)) reject("Letter already used.");
    state.guessed.push(value); state.wrong+=secret.word.includes(value)?0:1;
    state.masked=[...secret.word].map(ch=>state.guessed.includes(ch)?ch:"_").join("");
    state.winner=state.masked===secret.word?"Guessed":state.wrong>=6?"Out of guesses":"";
    if(state.winner) state.answer=secret.word; finished=!!state.winner;
  } else if(row.game==="Mastermind") {
    if(action!=="guess"||typeof value!=="string"||!/^[0-5]{4}$/.test(value)||state.winner) reject("Enter four digits from 0 to 5.");
    const digits=[...value].map(Number), remaining=Array(6).fill(0);
    let exact=0,misplaced=0;
    secret.code.forEach((d,i)=>{if(d===digits[i]) exact++; else remaining[d]++;});
    digits.forEach((d,i)=>{if(d!==secret.code[i]&&remaining[d]>0){misplaced++;remaining[d]--;}});
    state.guesses.push({value,exact,misplaced});
    state.winner=exact===4?"Cracked":state.guesses.length>=10?"Out of guesses":"";
    if(state.winner) state.answer=secret.code.join(""); finished=!!state.winner;
  } else if(row.game==="Memory") {
    const card=value, deck=secret.deck;
    if(action!=="flip"||!Number.isInteger(card)||card<0||card>=deck.length||state.winner) reject("Invalid card.");
    if(state.mismatchAt && Date.now()-state.mismatchAt>=1100){state.open=[];state.revealed={};state.mismatchAt=0;}
    if(state.matched.includes(card)) reject("That card is already matched.");
    if(state.open.includes(card)) reject("That card is already open.");
    if(state.open.length===2) reject("Wait for the cards to reset.");
    state.open.push(card); state.revealed[String(card)]=deck[card];
    if(state.open.length===2) {
      if(deck[state.open[0]]===deck[state.open[1]]) {
        state.matched=[...state.matched,...state.open]; state.open=[]; state.mismatchAt=0;
        state.scores[uid]=(state.scores[uid]||0)+1; nextTurn=uid;
      } else {
        state.mismatchAt=Date.now(); nextTurn=other;
      }
    } else nextTurn=uid;
    state.winner=state.matched.length===deck.length?"Completed":"";
    finished=!!state.winner;
  } else reject("Unsupported game.");
  const now=Date.now();
  const result=await env.DB.prepare("UPDATE rooms SET public_state=?,turn=?,status=?,updated_at=?,version=version+1 WHERE code=? AND turn=? AND version=?")
    .bind(JSON.stringify(state),finished?uid:nextTurn,finished?"finished":"playing",now,roomCode,uid,row.version).run();
  if(!result.meta.changes) return fail("The room changed. Refresh and try again.",409);
  return json({ok:true});
}
async function handle(request, env) {
  if(request.method==="OPTIONS") return new Response(null,{status:204,headers:{"access-control-allow-origin":"*","access-control-allow-headers":"authorization,content-type","access-control-allow-methods":"GET,POST,OPTIONS"}});
  let uid;
  try { uid=await authenticate(request); } catch(e) { return fail(e.message||"Unauthorized.",401); }
  const url=new URL(request.url), path=url.pathname.replace(/\/+$/,"");
  try {
    if(request.method==="POST"&&path==="/rooms") return await createRoom(request,env,uid);
    let match=path.match(/^\/rooms\/([A-HJ-NP-Z2-9]{6})$/);
    if(request.method==="GET"&&match) {
      const row=await roomFor(env.DB,match[1]);
      if(!row) return fail("Room not found.",404);
      try { return json({room:publicRoom(row,uid)}); } catch(e) { return fail(e.message,403); }
    }
    match=path.match(/^\/rooms\/([A-HJ-NP-Z2-9]{6})\/join$/);
    if(request.method==="POST"&&match) return await joinRoom(match[1],env,uid);
    match=path.match(/^\/rooms\/([A-HJ-NP-Z2-9]{6})\/move$/);
    if(request.method==="POST"&&match) return await submitMove(match[1],request,env,uid);
    return fail("Not found.",404);
  } catch(e) { return fail(e.message||"Server error.",400); }
}
function gameIs(game, expected) { return game===expected; }
export default { fetch:handle };
