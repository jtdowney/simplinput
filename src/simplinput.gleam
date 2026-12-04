//// Synchronous, cross-target standard input (stdin) reading for Gleam.

import gleam/bit_array
import gleam/bool
import gleam/io
import gleam/list
import gleam/result
import gleam/string

const default_chunk_size = 65_536

/// Errors that can occur when reading from stdin.
pub type InputError {
  /// End of input was reached before any bytes could be read.
  Eof
  /// Input bytes could not be decoded as valid UTF-8.
  NotUtf8
  /// An underlying OS or runtime I/O error occurred.
  ReadError(String)
}

@external(erlang, "simplinput_ffi", "read_bytes")
@external(javascript, "./simplinput_ffi.mjs", "readBytes")
fn do_read_bytes(count: Int) -> Result(BitArray, String)

@external(erlang, "simplinput_ffi", "read_line_bytes")
@external(javascript, "./simplinput_ffi.mjs", "readLineBytes")
fn do_read_line_bytes() -> Result(BitArray, String)

/// Returns `True` if stdin is attached to an interactive terminal.
@external(erlang, "simplinput_ffi", "is_tty")
@external(javascript, "./simplinput_ffi.mjs", "isTty")
pub fn is_tty() -> Bool

/// Reads all remaining bytes from stdin until EOF and decodes them as UTF-8.
pub fn read() -> Result(String, InputError) {
  use data <- result.try(read_bits())
  bit_array.to_string(data)
  |> result.replace_error(NotUtf8)
}

fn concat_chunks(chunks: List(BitArray)) -> BitArray {
  chunks
  |> list.reverse
  |> bit_array.concat
}

/// Reads all remaining bytes from stdin until EOF as a raw `BitArray`.
pub fn read_bits() -> Result(BitArray, InputError) {
  read_bits_loop([])
}

fn read_bits_loop(acc: List(BitArray)) -> Result(BitArray, InputError) {
  case do_read_bytes(default_chunk_size) {
    Error(message) -> Error(ReadError(message))
    Ok(<<>>) -> Ok(concat_chunks(acc))
    Ok(chunk) -> read_bits_loop([chunk, ..acc])
  }
}

/// Reads all remaining lines from stdin until EOF, stripping trailing `\r\n`
/// or `\n` from each line.
pub fn read_lines() -> Result(List(String), InputError) {
  read()
  |> result.map(split_lines)
}

fn split_lines(text: String) -> List(String) {
  case text {
    "" -> []
    _ -> split_lines_loop(string.split(text, "\n"), [])
  }
}

fn split_lines_loop(parts: List(String), acc: List(String)) -> List(String) {
  case parts {
    [] | [""] -> list.reverse(acc)
    [last] -> list.reverse([last, ..acc])
    [part, ..rest] -> {
      let line = case string.ends_with(part, "\r") {
        True -> string.drop_end(part, 1)
        False -> part
      }
      split_lines_loop(rest, [line, ..acc])
    }
  }
}

/// Reads a single line from stdin up to the next `\n` or EOF, stripping
/// trailing `\r\n` or `\n`.
pub fn read_line() -> Result(String, InputError) {
  case do_read_line_bytes() {
    Error(message) -> Error(ReadError(message))
    Ok(<<>>) -> Error(Eof)
    Ok(bytes) -> {
      use line <- result.map(
        bit_array.to_string(bytes)
        |> result.replace_error(NotUtf8),
      )

      // "\r\n" is a single grapheme, so this drops either "\n" or "\r\n"
      case string.ends_with(line, "\n") {
        True -> string.drop_end(line, 1)
        False -> line
      }
    }
  }
}

/// Reads up to `count` raw bytes from stdin.
pub fn read_chunk(count: Int) -> Result(BitArray, InputError) {
  read_chunk_loop(count, [])
}

fn read_chunk_loop(
  remaining: Int,
  acc: List(BitArray),
) -> Result(BitArray, InputError) {
  use <- bool.guard(when: remaining <= 0, return: Ok(concat_chunks(acc)))
  case do_read_bytes(remaining), acc {
    Error(message), _ -> Error(ReadError(message))
    Ok(<<>>), [] -> Error(Eof)
    Ok(<<>>), _ -> Ok(concat_chunks(acc))
    Ok(chunk), _ ->
      read_chunk_loop(remaining - bit_array.byte_size(chunk), [chunk, ..acc])
  }
}

/// Streams lines from stdin until EOF, folding them with `fun`.
///
/// For large inputs, `read()` followed by `string.split` is much faster.
pub fn fold_lines(
  from initial: acc,
  with fun: fn(acc, String) -> acc,
) -> Result(acc, InputError) {
  case read_line() {
    Error(Eof) -> Ok(initial)
    Error(err) -> Error(err)
    Ok(line) -> fold_lines(from: fun(initial, line), with: fun)
  }
}

/// Streams chunks of `size` bytes from stdin until EOF.
///
/// Accumulates full `size`-byte chunks until EOF (only the final chunk may be
/// shorter).
pub fn fold_chunks(
  size: Int,
  from initial: acc,
  with fun: fn(acc, BitArray) -> acc,
) -> Result(acc, InputError) {
  use <- bool.guard(when: size <= 0, return: Ok(initial))
  fold_chunks_loop(size, initial, fun)
}

fn fold_chunks_loop(
  size: Int,
  acc: acc,
  fun: fn(acc, BitArray) -> acc,
) -> Result(acc, InputError) {
  case read_chunk(size) {
    Error(Eof) -> Ok(acc)
    Error(err) -> Error(err)
    Ok(chunk) -> fold_chunks_loop(size, fun(acc, chunk), fun)
  }
}

/// Writes `message` to stdout and reads one line from stdin using the same
/// semantics as [`read_line`](#read_line).
pub fn prompt(message: String) -> Result(String, InputError) {
  io.print(message)
  read_line()
}
