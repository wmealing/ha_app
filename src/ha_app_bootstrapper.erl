-module(ha_app_bootstrapper).
-behaviour(gen_server).

-export([start_link/0, init/1, handle_call/3, handle_cast/2, handle_info/2, terminate/2, code_change/3]).

start_link() ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, [], []).

init([]) ->
    Nodes = ['node1@127.0.0.1', 'node2@127.0.0.1', 'node3@127.0.0.1'],
    self() ! bootstrap,
    {ok, #{nodes => Nodes}}.

handle_info(bootstrap, State = #{nodes := Nodes}) ->
    ClusterName = kv_store,
    ServerId = {ClusterName, node()},

    %% Ensure we are connected to the network
    [net_adm:ping(N) || N <- Nodes],

    case ra:overview() of
        system_not_started ->
            ra_system:start_default(),
            timer:send_after(500, bootstrap),
            {noreply, State};
        #{servers := Servers} ->
            case maps:find(ClusterName, Servers) of
                {ok, #{pid := undefined}} ->
                    io:format("~p: Restarting existing server ~p~n", [node(), ClusterName]),
                    ra:restart_server(ServerId),
                    cl_update:set_started([{ClusterName, N} || N <- Nodes]),
                    {noreply, State};
                {ok, _} ->
                    cl_update:set_started([{ClusterName, N} || N <- Nodes]),
                    {noreply, State};
                error ->
                    case node() == hd(Nodes) of
                        true ->
                            io:format("~p: Bootstrapping fresh cluster ~p~n", [node(), ClusterName]),
                            Machine = {module, my_kv_machine, #{nodes => Nodes}},
                            ServerIds = [{ClusterName, N} || N <- Nodes],
                            case ra:start_cluster(default, ClusterName, Machine, ServerIds) of
                                {ok, _, _} -> 
                                    cl_update:set_started(ServerIds),
                                    {noreply, State};
                                _ -> 
                                    timer:send_after(1000, bootstrap),
                                    {noreply, State}
                            end;
                        false ->
                            timer:send_after(1000, bootstrap),
                            {noreply, State}
                    end
            end
    end;
handle_info(_Info, State) ->
    {noreply, State}.

handle_call(_Req, _From, State) -> {reply, ok, State}.
handle_cast(_Msg, State) -> {noreply, State}.
terminate(_Reason, _State) -> ok.
code_change(_OldVsn, State, _Extra) -> {ok, State}.
