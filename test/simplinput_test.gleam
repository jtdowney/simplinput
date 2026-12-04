import argv
import child_process
import child_process/stdio
import gleam/int
import gleam/io
import gleam/list
import gleam/result
import gleam/string
import simplifile
import temporary

type Runtime {
  Erlang
  Node
  Deno
  Bun
}

type Case {
  Case(mode: String, input: BitArray, expected: String)
}

pub fn main() -> Nil {
  let runtimes = case argv.load().arguments {
    [] -> [Erlang, Node, Deno, Bun]
    names ->
      case list.try_map(names, parse_runtime) {
        Ok(parsed) -> parsed
        Error(message) -> panic as message
      }
  }

  run_runtimes(runtimes, 0)
}

fn parse_runtime(name: String) -> Result(Runtime, String) {
  case name {
    "erlang" -> Ok(Erlang)
    "node" -> Ok(Node)
    "deno" -> Ok(Deno)
    "bun" -> Ok(Bun)
    other -> Error("unknown runtime: " <> other)
  }
}

fn runtime_to_string(runtime: Runtime) -> String {
  case runtime {
    Erlang -> "erlang"
    Node -> "node"
    Deno -> "deno"
    Bun -> "bun"
  }
}

fn runtime_target_args(runtime: Runtime) -> List(String) {
  case runtime {
    Erlang -> ["--target", "erlang"]
    Node -> ["--target", "javascript", "--runtime", "node"]
    Deno -> ["--target", "javascript", "--runtime", "deno"]
    Bun -> ["--target", "javascript", "--runtime", "bun"]
  }
}

fn cases() -> List(Case) {
  let large_utf8 = string.repeat("a", 65_534) <> "🎉" <> string.repeat("b", 100)
  let long_line = string.repeat("x", 1000)
  let large_chunk = "A" <> string.repeat("b", 69_998) <> "Z"

  [
    Case("read", <<>>, "OK:\n"),
    Case("read_bits", <<>>, "OK:\n"),
    Case("read_lines", <<>>, "OK:0\n"),
    Case("read_line_loop", <<>>, "EOF\n"),
    Case("read_chunk_4", <<>>, "ERR:Eof\nERR:Eof\nERR:Eof\n"),
    Case("read_chunk_0", <<"hi">>, "OK:\nOK:hi\n"),
    Case("read_chunk_0", <<>>, "OK:\nOK:\n"),
    Case("read_chunk_neg", <<"hi">>, "OK:\nOK:hi\n"),
    Case("read_chunk_neg", <<>>, "OK:\nOK:\n"),
    Case("fold_lines", <<>>, "OK:0\n"),
    Case("fold_chunks_4", <<>>, "OK:\n"),
    Case("fold_chunks_0", <<"hi">>, "OK:\nOK:hi\n"),
    Case("fold_chunks_neg", <<"hi">>, "OK:\nOK:hi\n"),
    Case("read", <<"a\r\nb\nc">>, "OK:a\r\nb\nc\n"),
    Case("read", <<"🎉→✓\n">>, "OK:🎉→✓\n\n"),
    Case("read", <<large_utf8:utf8>>, "OK:" <> large_utf8 <> "\n"),
    Case(
      "read_line_loop",
      <<long_line:utf8, "\n">>,
      "L:" <> long_line <> "\nEOF\n",
    ),
    Case(
      "read_chunk_70000",
      <<large_chunk:utf8, "tail">>,
      "OK:" <> large_chunk <> "\nOK:tail\nERR:Eof\n",
    ),
    Case("read_lines", <<"a\rb\r\n\nc\r">>, "OK:3\nL:a\rb\nL:\nL:c\r\n"),
    Case("read_lines", <<"a\r\n\nb\n">>, "OK:3\nL:a\nL:\nL:b\n"),
    Case("read_lines", <<"\r\n">>, "OK:1\nL:\n"),
    Case("read_line_loop", <<"one\r\ntwo">>, "L:one\nL:two\nEOF\n"),
    Case("fold_lines", <<"x\r\ny">>, "OK:2\nL:x\nL:y\n"),
    Case("read", <<0xff, 0xfe, 0x0a>>, "ERR:NotUtf8\n"),
    Case("read_line_loop", <<0xff, 0xfe, 0x0a>>, "ERR:NotUtf8\n"),
    Case("read_lines", <<"ok\n", 0xff, 0xfe, 0x0a>>, "ERR:NotUtf8\n"),
    Case("fold_lines", <<"ok\n", 0xff, 0xfe, 0x0a>>, "ERR:NotUtf8\n"),
    Case("prompt", <<0xff, 0xfe, 0x0a>>, "Name: \nERR:NotUtf8\n"),
    Case("read_bits", <<0xff, 0xfe, 0x0a>>, "OK:FFFE0A\n"),
    Case(
      "read_chunk_4",
      <<1, 2, 3, 4, 5, 6>>,
      "OK:01020304\nOK:0506\nERR:Eof\n",
    ),
    Case("fold_chunks_4", <<1, 2, 3, 4, 5, 6>>, "OK:01020304,0506\n"),
    Case(
      "mixed_line_then_chunk",
      <<"header\n", 0xff, 0x00, 0x01, 0x02>>,
      "OK:header\nOK:FF000102\nERR:Eof\n",
    ),
    Case("prompt", <<"alice\r\n">>, "Name: \nRES:alice\n"),
    Case("prompt", <<>>, "Name: \nERR:Eof\n"),
    Case("prompt_unicode", <<"alice\n">>, "→ \n✓:alice\n"),
    Case("is_tty", <<>>, "TTY:false\n"),
  ]
}

fn run_runtimes(runtimes: List(Runtime), failures: Int) -> Nil {
  case runtimes {
    [] if failures > 0 ->
      panic as { int.to_string(failures) <> " integration case(s) failed" }
    [] -> io.println("All integration tests passed")
    [runtime, ..rest] -> {
      let failed =
        list.count(cases(), fn(test_case) { !run_case(runtime, test_case) })
      let runtime_name = runtime_to_string(runtime)
      case failed {
        0 -> io.println("Integration tests passed on " <> runtime_name)
        _ ->
          io.println(
            int.to_string(failed) <> " case(s) failed on " <> runtime_name,
          )
      }
      run_runtimes(rest, failures + failed)
    }
  }
}

fn run_case(runtime: Runtime, test_case: Case) -> Bool {
  let assert Ok(Ok(passed)) = {
    use stdin_path <- temporary.create(temporary.file())
    use stderr_path <- temporary.create(temporary.file())
    check_case(runtime, test_case, stdin_path:, stderr_path:)
  }
  passed
}

fn check_case(
  runtime: Runtime,
  test_case: Case,
  stdin_path stdin_path: String,
  stderr_path stderr_path: String,
) -> Bool {
  let target_args = runtime_target_args(runtime)

  let assert Ok(Nil) = simplifile.write_bits(stdin_path, test_case.input)

  // Stdin comes from a file so the child sees a real EOF; neither Erlang ports
  // nor child_process's JavaScript writer can reliably send bytes then close.
  // Stderr goes to a file so compiler output never mixes into stdout.
  let assert Ok(child_process.Output(status_code: status, output:)) =
    child_process.from_name("sh")
    |> child_process.args(
      [
        "-c",
        "err=\"$1\"; shift; exec gleam run --no-print-progress -m integration_cli \"$@\" <\"$0\" 2>\"$err\"",
        stdin_path,
        stderr_path,
      ]
      |> list.append(target_args)
      |> list.append(["--", test_case.mode]),
    )
    |> child_process.run(stdio.capture(capture_stderr: False))

  let passed = status == 0 && output == test_case.expected
  case passed {
    True -> Nil
    False -> {
      let stderr = simplifile.read(stderr_path) |> result.unwrap("")
      io.println(
        "FAIL "
        <> runtime_to_string(runtime)
        <> " "
        <> test_case.mode
        <> " (exit "
        <> int.to_string(status)
        <> ")\n  expected: "
        <> string.inspect(test_case.expected)
        <> "\n  actual:   "
        <> string.inspect(output)
        <> "\n  stderr:   "
        <> stderr,
      )
    }
  }

  passed
}
