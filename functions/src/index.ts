import { initializeApp } from "firebase-admin/app";
import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { randomInt } from "node:crypto";

initializeApp();
const db = getFirestore();
const GAMES = ["Memory", "XO", "Hangman", "Mastermind", "Connect 4"] as const;
type Game = typeof GAMES[number];
type Data = Record<string, any>;

function requireUid(request: { auth?: { uid: string } | null }): string {
  if (!request.auth?.uid) throw new HttpsError("unauthenticated", "Sign in first.");
  return request.auth.uid;
}
function reject(message: string): never {
  throw new HttpsError("failed-precondition", message);
}
function isGame(value: unknown): value is Game {
  return GAMES.includes(value as Game);
}
function makeCode(): string {
  const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  return Array.from({ length: 6 }, () => chars[randomInt(chars.length)]).join("");
}
function shuffle<T>(items: T[]): T[] {
  const result = [...items];
  for (let i = result.length - 1; i > 0; i--) {
    const j = randomInt(i + 1);
    [result[i], result[j]] = [result[j], result[i]];
  }
  return result;
}
function validateMemoryImages(value: unknown): string[] {
  if (!Array.isArray(value) || value.length < 2 || value.length > 12) {
    throw new HttpsError("invalid-argument", "Choose between 2 and 12 images for Memory.");
  }
  const urls = value.map((item) => {
    if (typeof item !== "string" || item.length > 2048) {
      throw new HttpsError("invalid-argument", "Invalid Memory image URL.");
    }
    let url: URL;
    try { url = new URL(item); } catch {
      throw new HttpsError("invalid-argument", "Invalid Memory image URL.");
    }
    if (url.protocol !== "https:" || url.hostname !== "res.cloudinary.com" ||
        !/^\/[^/]+\/image\/upload\//.test(url.pathname)) {
      throw new HttpsError("invalid-argument", "Memory images must be hosted on Cloudinary.");
    }
    return url.toString();
  });
  if (new Set(urls).size !== urls.length) {
    throw new HttpsError("invalid-argument", "Choose different images.");
  }
  return urls;
}
function xoWinner(board: string[]): string {
  const lines = [[0,1,2],[3,4,5],[6,7,8],[0,3,6],[1,4,7],[2,5,8],[0,4,8],[2,4,6]];
  for (const [a,b,c] of lines) {
    if (board[a] !== "" && board[a] === board[b] && board[b] === board[c]) return board[a];
  }
  return board.every(Boolean) ? "Draw" : "";
}
function connectWinner(board: string[], row: number, col: number, mark: string): string {
  for (const [dr,dc] of [[0,1],[1,0],[1,1],[1,-1]]) {
    let count = 1;
    for (const sign of [-1,1]) {
      let r = row + dr * sign, c = col + dc * sign;
      while (r >= 0 && r < 6 && c >= 0 && c < 7 && board[r*7+c] === mark) {
        count++; r += dr * sign; c += dc * sign;
      }
    }
    if (count >= 4) return mark;
  }
  return board.every(Boolean) ? "Draw" : "";
}

export const createRoom = onCall(async (request) => {
  const uid = requireUid(request);
  const game = request.data?.game;
  if (!isGame(game)) throw new HttpsError("invalid-argument", "Unknown game.");
  const imageUrls = game === "Memory" ? validateMemoryImages(request.data?.imageUrls) : [];
  for (let attempt = 0; attempt < 5; attempt++) {
    const code = makeCode();
    const roomRef = db.collection("rooms").doc(code);
    const privateRef = roomRef.collection("private").doc("server");
    try {
      await db.runTransaction(async (tx) => {
        const existing = await tx.get(roomRef);
        if (existing.exists) throw new HttpsError("already-exists", "Retry room creation.");
        let publicState: Data = {};
        const secret: Data = {};
        if (game === "XO") publicState = { board: Array(9).fill(""), winner: "" };
        if (game === "Connect 4") publicState = { board: Array(42).fill(""), winner: "" };
        if (game === "Memory") {
          secret.deck = shuffle(Array.from({ length: imageUrls.length }, (_, index) => [index, index]).flat());
          publicState = {
            imageUrls, open: [], matched: [], revealed: {},
            scores: { [uid]: 0 }, winner: ""
          };
        }
        if (game === "Hangman") {
          const words = ["PLANET","PURPLE","GARDEN","PUZZLE","FRIEND","GALAXY"];
          secret.word = words[randomInt(words.length)];
          publicState = { guessed: [], wrong: 0, masked: "_".repeat(String(secret.word).length), winner: "" };
        }
        if (game === "Mastermind") {
          secret.code = Array.from({ length: 4 }, () => randomInt(6));
          publicState = { guesses: [], winner: "" };
        }
        tx.create(roomRef, {
          game, players: { [uid]: "Player 1" }, turn: uid, status: "waiting",
          publicState, createdAt: FieldValue.serverTimestamp()
        });
        tx.create(privateRef, secret);
      });
      return { code };
    } catch (error) {
      if (attempt === 4) throw error;
    }
  }
  throw new HttpsError("internal", "Could not create a room.");
});

export const joinRoom = onCall(async (request) => {
  const uid = requireUid(request);
  const code = String(request.data?.code ?? "").trim().toUpperCase();
  if (!/^[A-HJ-NP-Z2-9]{6}$/.test(code)) throw new HttpsError("invalid-argument", "Invalid room code.");
  const ref = db.collection("rooms").doc(code);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    if (!snap.exists) reject("Room not found.");
    const room = snap.data()!;
    const players = room.players as Record<string,string>;
    if (players[uid]) return;
    if (room.status !== "waiting" || Object.keys(players).length !== 1) reject("Room is full or already started.");
    tx.update(ref, { players: { ...players, [uid]: "Player 2" }, status: "playing" });
  });
  return { code };
});

export const submitMove = onCall(async (request) => {
  const uid = requireUid(request);
  const code = String(request.data?.code ?? "").trim().toUpperCase();
  const action = request.data?.action;
  const value = request.data?.value;
  if (!/^[A-HJ-NP-Z2-9]{6}$/.test(code) || typeof action !== "string") {
    throw new HttpsError("invalid-argument", "Invalid move.");
  }
  const roomRef = db.collection("rooms").doc(code);
  const privateRef = roomRef.collection("private").doc("server");
  await db.runTransaction(async (tx) => {
    const [roomSnap, privateSnap] = await Promise.all([tx.get(roomRef), tx.get(privateRef)]);
    if (!roomSnap.exists || !privateSnap.exists) reject("Room not found.");
    const room = roomSnap.data()!;
    const players = room.players as Record<string,string>;
    if (!players[uid] || room.status !== "playing") reject("You are not an active player.");
    if (room.turn !== uid) reject("It is not your turn.");
    const game = room.game as Game;
    const state = { ...(room.publicState as Data) };
    const secret = privateSnap.data()!;
    const other = Object.keys(players).find((player) => player !== uid)!;
    let finished = false;
    let nextTurn = other;

    if (game === "XO") {
      const index = typeof value === "number" ? value : -1;
      if (action !== "place" || !Number.isInteger(index) || index < 0 || index > 8 || state.winner) reject("Invalid square.");
      const board = [...state.board] as string[];
      if (board[index] !== "") reject("That square is occupied.");
      board[index] = players[uid] === "Player 1" ? "X" : "O";
      state.board = board;
      state.winner = xoWinner(board);
      finished = !!state.winner;
    } else if (game === "Connect 4") {
      const column = typeof value === "number" ? value : -1;
      if (action !== "drop" || !Number.isInteger(column) || column < 0 || column > 6 || state.winner) reject("Invalid column.");
      const board = [...state.board] as string[];
      let row = -1;
      for (let r=5; r>=0; r--) if (board[r*7+column] === "") { row=r; break; }
      if (row < 0) reject("That column is full.");
      const mark = players[uid] === "Player 1" ? "X" : "O";
      board[row*7+column] = mark;
      state.board = board;
      state.winner = connectWinner(board,row,column,mark);
      finished = !!state.winner;
    } else if (game === "Hangman") {
      if (action !== "letter" || typeof value !== "string" || !/^[A-Z]$/.test(value) || state.winner) reject("Invalid letter.");
      const guessed = [...state.guessed] as string[];
      if (guessed.includes(value)) reject("Letter already used.");
      guessed.push(value);
      const word = String(secret.word);
      const wrong = Number(state.wrong) + (word.includes(value) ? 0 : 1);
      const masked = [...word].map((letter) => guessed.includes(letter) ? letter : "_").join("");
      state.guessed = guessed;
      state.wrong = wrong;
      state.masked = masked;
      state.winner = masked === word ? "Guessed" : wrong >= 6 ? "Out of guesses" : "";
      if (state.winner) state.answer = word;
      finished = !!state.winner;
    } else if (game === "Mastermind") {
      if (action !== "guess" || typeof value !== "string" || !/^[0-5]{4}$/.test(value) || state.winner) reject("Enter four digits from 0 to 5.");
      const codeDigits = secret.code as number[];
      const guess = [...value].map(Number);
      const exact = guess.filter((digit,index) => digit === codeDigits[index]).length;
      const remaining = Array(6).fill(0) as number[];
      codeDigits.forEach((digit,index) => { if (guess[index] !== digit) remaining[digit]++; });
      let misplaced = 0;
      guess.forEach((digit,index) => {
        if (guess[index] !== codeDigits[index] && remaining[digit] > 0) { misplaced++; remaining[digit]--; }
      });
      const guesses = [...state.guesses, { value, exact, misplaced }];
      state.guesses = guesses;
      state.winner = exact === 4 ? "Cracked" : guesses.length >= 10 ? "Out of guesses" : "";
      if (state.winner) state.answer = codeDigits.join("");
      finished = !!state.winner;
    } else if (game === "Memory") {
      const card = typeof value === "number" ? value : -1;
      const deck = secret.deck as number[];
      if (action !== "flip" || !Number.isInteger(card) || card < 0 || card >= deck.length || state.winner) reject("Invalid card.");
      const matched = [...state.matched] as number[];
      if (matched.includes(card)) reject("That card is already matched.");
      const open = [...state.open] as number[];
      if (open.includes(card)) reject("That card is already open.");
      const revealed = { ...state.revealed } as Record<string, number>;
      if (open.length === 2) {
        delete revealed[String(open[0])];
        delete revealed[String(open[1])];
        open.splice(0, 2);
      }
      if (open.includes(card)) reject("That card is not available.");
      open.push(card);
      revealed[String(card)] = deck[card];
      let nextMatched = matched;
      if (open.length === 2 && deck[open[0]] === deck[open[1]]) {
        nextMatched = [...matched, ...open];
        open.splice(0,2);
        nextTurn = uid;
      }
      state.open = open;
      state.matched = nextMatched;
      state.revealed = revealed;
      const scores = { ...(state.scores ?? {}) } as Record<string, number>;
      scores[uid] = Number(scores[uid] ?? 0) + (nextMatched.length - matched.length) / 2;
      state.scores = scores;
      state.winner = nextMatched.length === deck.length ? "Completed" : "";
      finished = !!state.winner;
    }
    tx.update(roomRef, {
      publicState: state, turn: finished ? uid : nextTurn,
      status: finished ? "finished" : "playing",
      updatedAt: FieldValue.serverTimestamp()
    });
  });
  return { ok: true };
});
