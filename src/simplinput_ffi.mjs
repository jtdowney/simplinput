import fs from "node:fs";
import tty from "node:tty";
import { BitArray$BitArray, Result$Error, Result$Ok } from "./gleam.mjs";

const STDIN_FD = 0;
const MAX_CHUNK_SIZE = 65_536;
const INITIAL_LINE_BUFFER_SIZE = 256;

function readRaw(buf) {
  while (true) {
    try {
      return fs.readSync(STDIN_FD, buf, 0, buf.length, null);
    } catch (err) {
      if (err?.code === "EAGAIN" || err?.code === "EWOULDBLOCK") continue;
      if (err?.code === "EOF") return 0;
      throw err;
    }
  }
}

export function readBytes(count) {
  try {
    const size = Math.min(count, MAX_CHUNK_SIZE);
    const buf = new Uint8Array(size);
    const n = readRaw(buf);
    return Result$Ok(BitArray$BitArray(n === size ? buf : buf.slice(0, n)));
  } catch (err) {
    return Result$Error(String(err?.message ?? err));
  }
}

export function readLineBytes() {
  const oneByte = new Uint8Array(1);
  let buf = new Uint8Array(INITIAL_LINE_BUFFER_SIZE);
  let len = 0;
  try {
    while (true) {
      if (readRaw(oneByte) === 0) {
        return Result$Ok(BitArray$BitArray(buf.slice(0, len)));
      }
      if (len === buf.length) {
        const grown = new Uint8Array(buf.length * 2);
        grown.set(buf);
        buf = grown;
      }
      if ((buf[len++] = oneByte[0]) === 0x0a) {
        return Result$Ok(BitArray$BitArray(buf.slice(0, len)));
      }
    }
  } catch (err) {
    return Result$Error(String(err?.message ?? err));
  }
}

export function isTty() {
  try {
    return tty.isatty(STDIN_FD);
  } catch {
    return false;
  }
}
