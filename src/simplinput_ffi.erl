-module(simplinput_ffi).

-export([read_bytes/1, read_line_bytes/0, is_tty/0]).

read_bytes(Count) ->
    read_raw(fun() -> file:read(standard_io, Count) end).

read_line_bytes() ->
    read_raw(fun() -> file:read_line(standard_io) end).

is_tty() ->
    case io:getopts(standard_io) of
        Opts when is_list(Opts) ->
            proplists:get_value(stdin, Opts) =:= true;
        _ ->
            false
    end.

%% file:read and file:read_line request latin1, so in binary latin1 mode the
%% bytes come back unchanged. The caller's options are restored afterwards
%% because leaving latin1 on would garble Unicode output.
read_raw(ReadFun) ->
    Prev =
        case io:getopts(standard_io) of
            Opts when is_list(Opts) ->
                [Opt || {K, _} = Opt <- Opts, K =:= binary orelse K =:= encoding];
            _ ->
                []
        end,
    case io:setopts(standard_io, [binary, {encoding, latin1}]) of
        ok ->
            try ReadFun() of
                {ok, Bytes} ->
                    {ok, Bytes};
                eof ->
                    {ok, <<>>};
                {error, Reason} ->
                    read_error(Reason)
            after
                io:setopts(standard_io, Prev)
            end;
        {error, Reason} ->
            read_error(Reason)
    end.

read_error(Reason) ->
    {error,
     unicode:characters_to_binary(
         io_lib:format("~p", [Reason]))}.
