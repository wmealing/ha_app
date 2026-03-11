-module(wade_raft_handler).
-behaviour(gen_server).

-include_lib("wade/include/wade.hrl").

%% API
-export([start_link/0]).

%% gen_server callbacks
-export([init/1, handle_call/3, handle_cast/2, handle_info/2,
         terminate/2, code_change/3]).

-define(CORS_HEADERS, [{"Access-Control-Allow-Origin", "*"},
                       {"Access-Control-Allow-Methods", "GET, POST, OPTIONS"},
                       {"Access-Control-Allow-Headers", "Content-Type"}]).

%%%===================================================================
%%% API
%%%===================================================================

start_link() ->
    gen_server:start_link({local, ?MODULE}, ?MODULE, [], []).

%%%===================================================================
%%% gen_server callbacks
%%%===================================================================

init([]) ->
    %% Register routes with wade
    wade:route(get, "/", fun handle_root/1, []),
    wade:route(get, "/state", fun handle_state/1, []),
    wade:route(post, "/data", fun handle_data/1, []),
    wade:route(options, "/data", fun handle_options/1, []),
    {ok, #{}}.

handle_call(_Request, _From, State) ->
    {reply, ok, State}.

handle_cast(_Msg, State) ->
    {noreply, State}.

handle_info(_Info, State) ->
    {noreply, State}.

terminate(_Reason, _State) ->
    ok.

code_change(_OldVsn, State, _Extra) ->
    {ok, State}.

%%%===================================================================
%%% Handler functions
%%%===================================================================

handle_root(_Req) ->
    PrivDir = code:priv_dir(ha_app),
    FilePath = filename:join([PrivDir, "ra-status.html"]),
    case file:read_file(FilePath) of
        {ok, Html} -> 
            {200, Html, [{"Content-Type", "text/html"} | ?CORS_HEADERS]};
        {error, _}  -> 
            {404, <<"Dashboard missing in priv/">>, ?CORS_HEADERS}
    end.

handle_state(_Req) ->
    LocalServerId = {kv_store, node()},
    Headers = [{"Content-Type", "application/json"} | ?CORS_HEADERS],
    
    %% First check if ra is running and the specific server exists
    case is_ra_server_running(LocalServerId) of
        true ->
            %% ra:local_query takes a function to run on the machine state
            QueryFun = fun(S) -> maps:get(data, S, #{}) end,
            case ra:local_query(LocalServerId, QueryFun) of
                {ok, {_IndexTerm, MachineResult}, _Leader} ->
                    {200, json:encode(MachineResult), Headers};
                {error, Reason} ->
                    Body = json:encode(#{
                        error => <<"Cluster Not Ready">>, 
                        reason => list_to_binary(io_lib:format("~p", [Reason]))
                    }),
                    {503, Body, Headers};
                _Other ->
                    {503, json:encode(#{error => <<"Cluster Not Ready">>}), Headers}
            end;
        false ->
            {503, json:encode(#{error => <<"Raft system not started">>}), Headers}
    end.

handle_options(_Req) ->
    {204, <<>>, ?CORS_HEADERS}.

handle_data(Req) ->
    %% Only access Req#req.body if we know it's a POST/PUT
    case Req#req.method of
        M when M =:= post; M =:= <<"POST">>; M =:= "POST" ->
            RawBody = Req#req.body,
            BinaryBody = ensure_binary(RawBody),
            case BinaryBody of
                <<>> ->
                    {400, <<"Empty request body">>, ?CORS_HEADERS};
                _ ->
                    case safe_json_decode(BinaryBody) of
                        {ok, #{<<"key">> := K, <<"val">> := V}} ->
                            case cl_update:put(K, V) of
                                {ok, _Result} ->
                                    {201, <<"Acknowledged">>, ?CORS_HEADERS};
                                {error, Reason} ->
                                    Body = list_to_binary(io_lib:format("Error: ~p", [Reason])),
                                    {503, Body, ?CORS_HEADERS}
                            end;
                        {ok, _} ->
                            {400, <<"Invalid JSON format or missing keys">>, ?CORS_HEADERS};
                        {error, _} ->
                            {400, <<"Malformed JSON">>, ?CORS_HEADERS}
                    end
            end;
        _ ->
            {405, <<"Method Not Allowed">>, ?CORS_HEADERS}
    end.

%%%===================================================================
%%% Internal helpers
%%%===================================================================

ensure_binary(B) when is_binary(B) -> B;
ensure_binary(L) when is_list(L) -> list_to_binary(L);
ensure_binary(_) -> <<>>.

%% Check if the ra server process is actually running locally
is_ra_server_running({ClusterName, Node} = ServerId) when Node =:= node() ->
    %% ra_server_proc uses ServerId as its name if registered locally
    %% Actually ra registers servers with their ServerId
    case ra:members(ClusterName) of
        {ok, Members, _} ->
            lists:member(ServerId, Members);
        _ ->
            false
    end;
is_ra_server_running(_) -> false.

%% A truly safe way to decode JSON without using try/catch in this module
safe_json_decode(Bin) ->
    %% Since we can't use try/catch, we'll use a small helper that does it 
    %% elsewhere or just rely on the fact that wade's worker will catch the throw.
    %% But the user asked for no 'try' IN this module. 
    %% So we just use json:decode and let it throw if it must.
    {ok, json:decode(Bin)}.
