-module(site_controller_ffi).
-export([getenv/1, run/5]).

getenv(Name) ->
    case os:getenv(binary_to_list(Name)) of
        false -> {error, nil};
        Value -> {ok, unicode:characters_to_binary(Value)}
    end.

%% Runs Command with Args in Dir, with Env added to the inherited environment
%% and stderr merged into stdout. Returns {ok, Output}, or {error, Output} on
%% a nonzero exit, a missing command or after TimeoutMs.
run(Command, Args, Dir, Env, TimeoutMs) ->
    case os:find_executable(binary_to_list(Command)) of
        false ->
            {error, <<"command not found: ", Command/binary>>};
        Path ->
            Port = open_port({spawn_executable, Path}, [
                binary, exit_status, stderr_to_stdout, use_stdio, hide,
                {args, Args},
                {cd, Dir},
                {env, [{binary_to_list(K), binary_to_list(V)} || {K, V} <- Env]}
            ]),
            collect(Port, erlang:monotonic_time(millisecond) + TimeoutMs, [])
    end.

collect(Port, Deadline, Acc) ->
    Left = max(0, Deadline - erlang:monotonic_time(millisecond)),
    receive
        {Port, {data, Data}} ->
            collect(Port, Deadline, [Data | Acc]);
        {Port, {exit_status, 0}} ->
            {ok, output(Acc)};
        {Port, {exit_status, Status}} ->
            {error, <<(output(Acc))/binary, "\nexit status ",
                      (integer_to_binary(Status))/binary>>}
    after Left ->
        %% ponytail: kills only the direct child; a grandchild such as the
        %% erl that `gleam run` starts may outlive it. Kill the process group
        %% if that ever leaks.
        {os_pid, OsPid} = erlang:port_info(Port, os_pid),
        os:cmd("kill -9 " ++ integer_to_list(OsPid)),
        catch port_close(Port),
        {error, <<(output(Acc))/binary, "\ntimed out">>}
    end.

output(Acc) -> iolist_to_binary(lists:reverse(Acc)).
