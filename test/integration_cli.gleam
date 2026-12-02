import argv
import gleam/bit_array
import gleam/int
import gleam/io
import gleam/list
import gleam/result
import gleam/string
import simplinput

pub fn main() -> Nil {
  case argv.load().arguments {
    ["read"] -> print_string_result(simplinput.read())
    ["read_bits"] -> print_bits_result(simplinput.read_bits())
    ["read_lines"] -> print_lines_result(simplinput.read_lines())
    ["read_line_loop"] -> read_line_loop()
    ["read_chunk_4"] -> {
      print_bits_result(simplinput.read_chunk(4))
      print_bits_result(simplinput.read_chunk(4))
      print_bits_result(simplinput.read_chunk(4))
    }
    ["read_chunk_0"] -> {
      print_bits_result(simplinput.read_chunk(0))
      print_string_result(simplinput.read())
    }
    ["read_chunk_70000"] -> {
      print_chunk_text_result(simplinput.read_chunk(70_000))
      print_chunk_text_result(simplinput.read_chunk(70_000))
      print_chunk_text_result(simplinput.read_chunk(70_000))
    }
    ["read_chunk_neg"] -> {
      print_bits_result(simplinput.read_chunk(-1))
      print_string_result(simplinput.read())
    }
    ["fold_lines"] ->
      simplinput.fold_lines(from: [], with: fn(acc, line) { [line, ..acc] })
      |> result.map(list.reverse)
      |> print_lines_result
    ["fold_chunks_4"] -> print_folded_chunks(4)
    ["fold_chunks_0"] -> {
      print_folded_chunks(0)
      print_string_result(simplinput.read())
    }
    ["fold_chunks_neg"] -> {
      print_folded_chunks(-1)
      print_string_result(simplinput.read())
    }
    ["mixed_line_then_chunk"] -> {
      print_string_result(simplinput.read_line())
      print_bits_result(simplinput.read_chunk(4))
      print_bits_result(simplinput.read_chunk(4))
    }
    ["prompt"] -> run_prompt("Name: ", "RES:")
    ["prompt_unicode"] -> run_prompt("→ ", "✓:")
    ["is_tty"] ->
      case simplinput.is_tty() {
        True -> io.println("TTY:true")
        False -> io.println("TTY:false")
      }
    arguments -> io.println("ERR:unknown_mode:" <> string.join(arguments, " "))
  }
}

fn read_line_loop() -> Nil {
  case simplinput.read_line() {
    Ok(line) -> {
      io.println("L:" <> line)
      read_line_loop()
    }
    Error(simplinput.Eof) -> io.println("EOF")
    Error(error) -> io.println("ERR:" <> format_error(error))
  }
}

fn print_lines_result(
  result: Result(List(String), simplinput.InputError),
) -> Nil {
  case result {
    Ok(lines) -> {
      io.println("OK:" <> int.to_string(list.length(lines)))
      list.each(lines, fn(line) { io.println("L:" <> line) })
    }
    Error(error) -> io.println("ERR:" <> format_error(error))
  }
}

fn print_folded_chunks(size: Int) -> Nil {
  case
    simplinput.fold_chunks(size, from: [], with: fn(acc, chunk) {
      [bit_array.base16_encode(chunk), ..acc]
    })
  {
    Ok(reversed) ->
      io.println("OK:" <> string.join(list.reverse(reversed), with: ","))
    Error(error) -> io.println("ERR:" <> format_error(error))
  }
}

fn run_prompt(message: String, ok_prefix: String) -> Nil {
  case simplinput.prompt(message) {
    Ok(line) -> io.println("\n" <> ok_prefix <> line)
    Error(error) -> io.println("\nERR:" <> format_error(error))
  }
}

fn print_chunk_text_result(
  result: Result(BitArray, simplinput.InputError),
) -> Nil {
  result
  |> result.try(fn(bits) {
    bit_array.to_string(bits)
    |> result.replace_error(simplinput.NotUtf8)
  })
  |> print_string_result
}

fn print_string_result(result: Result(String, simplinput.InputError)) -> Nil {
  case result {
    Ok(text) -> io.println("OK:" <> text)
    Error(error) -> io.println("ERR:" <> format_error(error))
  }
}

fn print_bits_result(result: Result(BitArray, simplinput.InputError)) -> Nil {
  case result {
    Ok(bits) -> io.println("OK:" <> bit_array.base16_encode(bits))
    Error(error) -> io.println("ERR:" <> format_error(error))
  }
}

fn format_error(error: simplinput.InputError) -> String {
  case error {
    simplinput.Eof -> "Eof"
    simplinput.NotUtf8 -> "NotUtf8"
    simplinput.ReadError(message) -> "ReadError:" <> message
  }
}
