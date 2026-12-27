const GAMES = ["Memory", "XO", "Hangman", "Mastermind", "Connect 4", "Ludo", "Battleship", "Dots & Boxes"];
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
  if (game === "Ludo") state = { tokens: { [uid]: [-1,-1,-1,-1] }, dice: 0, lastRoll: 0, winner: "" };
  if (game === "Battleship") { secret.fleets = {}; state = { phase: "setup", ready: {}, shots: {}, winner: "" }; }
  if (game === "Dots & Boxes") state = { h: Array(20).fill(false), v: Array(20).fill(false), boxes: Array(16).fill(""), scores: {}, winner: "" };
  if (game === "Memory") {
    secret.deck = shuffle(Array.from({length:images.length}, (_,i)=>[i,i]).flat());
    state = { imageUrls:images, open:[], matched:[], revealed:{}, scores:{[uid]:0}, winner:"", mismatchAt:0 };
  }
  if (game === "Hangman" || game === "Mastermind") {
    secret.choices = {};
    state = { phase:"setup", ready:{}, guesses:{}, winner:"" };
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
function cleanName(value) { return typeof value === "string" ? value.trim().slice(0, 20) || "Player" : "Player"; }
function publicRoom(row, uid) {
  const players = JSON.parse(row.players);
  const state = JSON.parse(row.public_state);
  if (!players[uid]) throw new Error("You are not a member of this room.");
  if (row.game === "Memory" && state.mismatchAt && Date.now() - state.mismatchAt >= 1100) {
    state.open = []; state.revealed = {}; state.mismatchAt = 0;
  }
  if (row.game === "Battleship") {
    const secret = JSON.parse(row.private_state);
    state.myShots = state.shots?.[uid] || [];
    state.myReady = !!secret.fleets?.[uid];
    state.myChoice = state.myReady;
  }
  if (row.game === "Ludo") {
    const other = Object.keys(players).find(p => p !== uid);
    state.myTokens = state.tokens?.[uid] || [-1,-1,-1,-1];
    state.opponentTokens = state.tokens?.[other] || [-1,-1,-1,-1];
  }
  if (row.game === "Ludo") {
    const other = Object.keys(players).find(p => p !== uid);
    state.myTokens = state.tokens?.[uid] || [-1,-1,-1,-1];
    state.opponentTokens = state.tokens?.[other] || [-1,-1,-1,-1];
  }
  if (row.game === "Hangman" || row.game === "Mastermind") {
    const secret = JSON.parse(row.private_state);
    const other = Object.keys(players).find(p => p !== uid);
    state.myChoice = !!secret.choices?.[uid];
    state.myGuesses = state.guesses?.[uid] || [];
    state.opponentGuesses = state.guesses?.[other] || [];
    if (row.game === "Hangman") {
      const target = secret.choices?.[other] || "";
      const letters = state.myGuesses.map(g => g.value);
      state.masked = target ? [...target].map(c => letters.includes(c) ? c : "_").join("") : "_____";
      state.guessed = letters;
      state.wrong = state.myGuesses.filter(g => !g.hit).length;
      if (state.winner) state.answer = target;
    }
    state.guesses = state.myGuesses;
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
  state.names = { [uid]: cleanName(body.name) };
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
async function joinRoom(roomCode, env, uid, request) {
  const body = await request.json().catch(() => ({}));
  if (!/^[A-HJ-NP-Z2-9]{6}$/.test(roomCode)) return fail("Invalid room code.");
  const row=await roomFor(env.DB,roomCode);
  if(!row) return fail("Room not found.",404);
  const players=JSON.parse(row.players);
  if(players[uid]) return json({code:roomCode});
  if(row.status!=="waiting" || Object.keys(players).length!==1) return fail("Room is full or already started.",409);
  players[uid]="Player 2";
  const state = JSON.parse(row.public_state);
  state.names ||= {};
  state.names[uid] = cleanName(body.name);
  const result=await env.DB.prepare("UPDATE rooms SET players=?,public_state=?,status='playing',updated_at=?,version=version+1 WHERE code=? AND status='waiting' AND version=?")
    .bind(JSON.stringify(players),JSON.stringify(state),Date.now(),roomCode,row.version).run();
  if(!result.meta.changes) return fail("Room changed. Please try again.",409);
  return json({code:roomCode});
}
async function submitMove(roomCode, request, env, uid) {
  const body=await request.json(), action=body.action, value=body.value;
  const row=await roomFor(env.DB,roomCode);
  if(!row) return fail("Room not found.",404);
  const players=JSON.parse(row.players);
  if(!players[uid] || row.status!=="playing") return fail("You are not an active player.",403);
  if(row.turn!==uid && !(["Hangman","Mastermind","Battleship"].includes(row.game) && JSON.parse(row.public_state).phase==="setup")) return fail("It is not your turn.",409);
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
  } else if(row.game==="Hangman" || row.game==="Mastermind") {
    if (state.winner) reject("Game finished.");
    secret.choices ||= {};
    if (state.phase === "setup") {
      if (action !== "secret" || secret.choices[uid]) reject("Choice already locked.");
      if (row.game === "Hangman" ? (typeof value !== "string" || !/^[A-Z]{5}$/.test(value)) :
          (typeof value !== "string" || !/^[0-5]{4}$/.test(value))) reject("Invalid secret.");
      secret.choices[uid] = value;
      state.ready[uid] = true;
      if (secret.choices[other]) { state.phase = "guess"; nextTurn = Object.keys(players).find(p=>players[p]==="Player 1"); }
      else nextTurn = uid;
    } else {
      const target = secret.choices[other];
      if (!target) reject("Waiting for opponent.");
      const guesses = state.guesses[uid] ||= [];
      if (row.game === "Hangman") {
        if (action !== "letter" || typeof value !== "string" || !/^[A-Z]$/.test(value) || guesses.some(g=>g.value===value)) reject("Invalid letter.");
        guesses.push({value,hit:target.includes(value)});
        const letters = guesses.map(g=>g.value);
        if ([...target].every(c=>letters.includes(c))) state.winner = players[uid];
      } else {
        if (action !== "guess" || typeof value !== "string" || !/^[0-5]{4}$/.test(value)) reject("Invalid colors.");
        let exact=0,misplaced=0; const remaining=Array(6).fill(0);
        [...target].forEach((c,i)=>{if(c===value[i]) exact++; else remaining[Number(c)]++;});
        [...value].forEach((c,i)=>{if(c!==target[i] && remaining[Number(c)]>0){misplaced++;remaining[Number(c)]--;}});
        guesses.push({value,exact,misplaced});
        if (exact===4) state.winner=players[uid];
      }
      finished=!!state.winner;
    }
  } else if(row.game==="Ludo") {
    state.tokens[uid] ||= [-1,-1,-1,-1];
    if (action === "roll") {
      if (state.dice !== 0) reject("Move a token before rolling again.");
      state.dice = randomInt(6) + 1; state.lastRoll = state.dice; nextTurn = uid;
    } else if (action === "token") {
      const i=value;
      if(state.dice<1 || !Number.isInteger(i) || i<0 || i>3) reject("Roll the dice first.");
      const positions=state.tokens[uid];
      if(positions[i]===-1 && state.dice!==6) reject("You need a six to bring a token out.");
      if(positions[i]>=57) reject("That token has finished.");
      const next=positions[i]===-1?0:positions[i]+state.dice;
      if(next>57) reject("You need an exact roll to finish.");
      positions[i]=next; state.dice=0;
      state.winner=positions.every(p=>p===57)?players[uid]:""; finished=!!state.winner;
      nextTurn=finished || state.lastRoll!==6 ? other : uid;
    } else reject("Invalid Ludo move.");
  } else if(row.game==="Battleship") {
    secret.fleets ||= {};
    if(state.winner) reject("Game finished.");
    if(state.phase==="setup") {
      if(action!=="fleet" || secret.fleets[uid]) reject("Fleet already placed.");
      const occupied=new Set(), ships=[];
      for(const length of [4,3,2,2]) {
        let cells, attempts=0;
        do {
          const horizontal=randomInt(2)===0, row=randomInt(8), col=randomInt(8);
          cells=Array.from({length},(_,n)=>horizontal?row*8+col+n:(row+n)*8+col);
          if (horizontal && col + length > 8) cells = [64];
          if (!horizontal && row + length > 8) cells = [64];
          attempts++;
        } while(cells.some(c=>c>=64 || occupied.has(c)) && attempts<200);
        cells.forEach(c=>occupied.add(c)); ships.push(...cells);
      }
      secret.fleets[uid]=ships; state.ready[uid]=true;
      if(secret.fleets[other]) {state.phase="battle";nextTurn=Object.keys(players).find(p=>players[p]==="Player 1");}
      else nextTurn=uid;
    } else {
      if(action!=="shot" || !Number.isInteger(value) || value<0 || value>=64) reject("Invalid target.");
      const shots=state.shots[uid] ||= [];
      if(shots.some(x=>x.i===value)) reject("You already fired there.");
      const hit=secret.fleets[other].includes(value); shots.push({i:value,hit});
      if(secret.fleets[other].every(cell=>shots.some(x=>x.i===cell && x.hit))) state.winner=players[uid];
      finished=!!state.winner; nextTurn=finished?uid:other;
    }
  } else if(row.game==="Dots & Boxes") {
    if(state.winner) reject("Game finished.");
    if(action!=="edge" || !Number.isInteger(value) || value<0 || value>=40) reject("Invalid line.");
    const horizontal=value<20, index=horizontal?value:value-20, edges=horizontal?state.h:state.v;
    if(edges[index]) reject("That line is already drawn.");
    edges[index]=true; let completed=0;
    for(let r=0;r<4;r++) for(let c=0;c<4;c++) {
      const b=r*4+c; if(state.boxes[b]) continue;
      const top=r*5+c, bottom=(r+1)*5+c, left=20+r*4+c, right=20+r*4+c+1;
      if(state.h[top]&&state.h[bottom]&&state.v[left]&&state.v[right]) {state.boxes[b]=players[uid];completed++;}
    }
    if(completed) state.scores[uid]=(state.scores[uid]||0)+completed;
    if(state.boxes.every(Boolean)) {
      const a=state.scores[uid]||0,b=state.scores[other]||0;
      state.winner=a===b?"Draw":a>b?players[uid]:players[other];
    }
    finished=!!state.winner; nextTurn=completed?uid:other;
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
  const result=await env.DB.prepare("UPDATE rooms SET public_state=?,private_state=?,turn=?,status=?,updated_at=?,version=version+1 WHERE code=? AND version=?")
    .bind(JSON.stringify(state),JSON.stringify(secret),finished?uid:nextTurn,finished?"finished":"playing",now,roomCode,row.version).run();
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
    if(request.method==="POST"&&match) return await joinRoom(match[1],env,uid,request);
    match=path.match(/^\/rooms\/([A-HJ-NP-Z2-9]{6})\/move$/);
    if(request.method==="POST"&&match) return await submitMove(match[1],request,env,uid);
    return fail("Not found.",404);
  } catch(e) { return fail(e.message||"Server error.",400); }
}
function gameIs(game, expected) { return game===expected; }
export default { fetch:handle };
