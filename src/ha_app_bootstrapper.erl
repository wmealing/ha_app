-module(ha_app_bootstrapper).

-behaviour(gen_server).

-export([start_link/0]).
-export([init/1, handle_call/3, handle_cast/2, handle_info/2,
         terminate/2, code_change/3]).

%% API.
-export([get_state/0]).

-define(SERVER, ?MODULE).

start_link() ->
    gen_server:start_link({local, ?SERVER}, ?MODULE, [], []).

init([]) ->
    process_flag(trap_exit, true),
    Nodes = ['node1@127.0.0.1', 'node2@127.0.0.1', 'node3@127.0.0.1'],

    % Give a moment for the current node to fully start and register
    timer:sleep( 500 ),
    io:format("Bootstrapper started. Pinging peers: ~p~n", [Nodes]),
    self() ! {ping_peers, Nodes},
    {ok, #{nodes => Nodes, started => []}}.

handle_call(get_state, _From, State) ->
    Reply = {ok, State},
    {reply, Reply, State};
handle_call(_Request, _From, State) ->
    {noreply, State}.

handle_cast(_Msg, State) ->
    {noreply, State}.

handle_info({ping_peers, Nodes}, State) ->
    SelfNode = node(),
    OtherNodes = lists:delete(SelfNode, Nodes),
    io:format("Pinging other nodes: ~p~n", [OtherNodes]),
    ping_all_peers(OtherNodes),

    %% The Ra application has to be started on all nodes before it can be used.
    [rpc:call(N, ra, start, []) || N <- Nodes],

    %% Create some Ra server IDs to pass to the configuration. These IDs will be
    %% used to address Ra nodes in Ra API functions.
    ServerIds = [{kv_store, N} || N <- Nodes],

    ClusterName = kv_store,
    Machine = {module, my_kv_machine, #{nodes => Nodes}},

    io:format("~p: ra:start() called. Starting RA cluster with nodes: ~p~n", [node(), Nodes]),

    NewState = start_cluster(ClusterName,Machine,ServerIds,State),
    
    %% Even if start_cluster didn't "start" new servers (e.g. they were already running),
    %% we want cl_update to know about the ServerIds so it can query/process commands.
    cl_update:set_started(ServerIds),

    {noreply, NewState}.

start_cluster(ClusterName,Machine,ServerIds,State) ->
    io:format("RA:START CLUSTER ISSUED for ~p~n", [ClusterName]),
    case ra:start_cluster(default, ClusterName, Machine, ServerIds) of
        {ok, Started, _NotStarted} ->
            io:format("~p: RA cluster start command successful. Started: ~p~n", [node(), Started]),
            State#{started => Started};
        {error, {already_started, _}} ->
            io:format("~p: RA cluster already started.~n", [node()]),
            State#{started => ServerIds};
         Error ->
            io:format("~p: RA cluster start failed: ~p~n", [node(), Error]),
            State
    end.

terminate(_Reason, _State) ->
    ok.

code_change(_OldVsn, State, _Extra) ->
    {ok, State}.

%% Internal functions
ping_all_peers([]) ->
    ok;
ping_all_peers([Node | Rest]) ->
    case net_adm:ping(Node) of
        pong ->
            io:format("Successfully pinged ~p~n", [Node]),
            ping_all_peers(Rest);
        pang ->
            io:format("Failed to ping ~p. Retrying in 2 seconds...~n", [Node]),
            timer:sleep(2000),
            ping_all_peers([Node | Rest]) % Retry current node
    end.


get_state() ->
    gen_server:call(?SERVER, get_state).

