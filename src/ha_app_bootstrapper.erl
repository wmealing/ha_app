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

    %% Ensure we are connected to the network, and note who answered.
    Reachable = lists:usort(
                  [node() | [N || N <- Nodes, net_adm:ping(N) =:= pong]]),
    Quorum = (length(Nodes) div 2) + 1,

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
                error when length(Reachable) < Quorum ->
                    %% Not enough nodes up yet to safely form/join the cluster.
                    timer:send_after(1000, bootstrap),
                    {noreply, State};
                error ->
                    %% A quorum of configured nodes is reachable. Deterministically
                    %% pick the lowest-named reachable node to initiate cluster
                    %% formation, so we don't race multiple start_cluster calls.
                    Initiator = lists:min(Reachable),
                    Machine = {module, my_kv_machine, #{nodes => Nodes}},
                    ServerIds = [{ClusterName, N} || N <- Nodes],
                    case node() == Initiator of
                        true ->
                            io:format("~p: Bootstrapping fresh cluster ~p with quorum ~p/~p nodes (~p)~n",
                                       [node(), ClusterName, length(Reachable), length(Nodes), Reachable]),
                            case ra:start_cluster(default, ClusterName, Machine, ServerIds) of
                                {ok, Started, _NotStarted} ->
                                    cl_update:set_started(Started),
                                    {noreply, State};
                                _ ->
                                    timer:send_after(1000, bootstrap),
                                    {noreply, State}
                            end;
                        false ->
                            %% Someone else is forming (or has already formed) the
                            %% cluster. We may have missed the initial rpc (e.g. we
                            %% were down), so try to join/catch up directly.
                            case ra:start_server(default, ClusterName, ServerId, Machine, ServerIds) of
                                ok ->
                                    cl_update:set_started(ServerIds),
                                    {noreply, State};
                                _ ->
                                    timer:send_after(1000, bootstrap),
                                    {noreply, State}
                            end
                    end
            end
    end;
handle_info(_Info, State) ->
    {noreply, State}.

handle_call(_Req, _From, State) -> {reply, ok, State}.
handle_cast(_Msg, State) -> {noreply, State}.
terminate(_Reason, _State) -> ok.
code_change(_OldVsn, State, _Extra) -> {ok, State}.
