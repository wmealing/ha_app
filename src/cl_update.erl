-module(cl_update).

-behaviour(gen_server).

%% API
-export([start_link/0]).

%% gen_server callbacks
-export([init/1, handle_call/3, handle_cast/2, handle_info/2,
         terminate/2, code_change/3, format_status/1]).

-export([set_started/1, put/2, get/1, get_all/0]).

-define(SERVER, ?MODULE).

%%%===================================================================
%%% API
%%%===================================================================

start_link() ->
    gen_server:start_link({local, ?SERVER}, ?MODULE, [], []).

%%%===================================================================
%%% gen_server callbacks
%%%===================================================================

init([]) ->
    process_flag(trap_exit, true),
    {ok, #{started => []}}.

handle_call({set_started, S}, _From, State) ->
    Reply = ok,
    NewState =  State#{started := S},
    {reply, Reply, NewState};

handle_call({put, Key, Value}, _From, State) ->
    case maps:get(started, State, []) of
        [] ->
            {reply, {error, no_servers}, State};
        ServersStarted ->
            try
                case ra:process_command(kv_store, {put, Key, Value}) of
                    {ok, Result, _LeaderId} ->
                        {reply, {ok, Result}, State};
                    {error, Reason} ->
                        {reply, {error, Reason}, State}
                end
            catch
                _:_ -> {reply, {error, cluster_not_ready}, State}
            end
    end;

handle_call({get, Key}, _From, State) ->
    case maps:get(started, State, []) of
        [] ->
            {reply, {error, no_servers}, State};
        _ServersStarted ->
            try
                case ra:process_command(kv_store, {get, Key}) of
                    {ok, Result, _LeaderId} ->
                        {reply, {ok, Result}, State};
                    {error, Reason} ->
                        {reply, {error, Reason}, State}
                end
            catch
                _:_ -> {reply, {error, cluster_not_ready}, State}
            end
    end;

handle_call(get_all, _From, State) ->
    case maps:get(started, State, []) of
        [] ->
            {reply, {error, no_servers}, State};
        _ServersStarted ->
            try
                case ra:process_command(kv_store, get_all) of
                    {ok, Result, _LeaderId} ->
                        {reply, {ok, Result}, State};
                    {error, Reason} ->
                        {reply, {error, Reason}, State}
                end
            catch
                _:_ -> {reply, {error, cluster_not_ready}, State}
            end
    end;

handle_call(Request, _From, State) ->
    io:format("Unknown Request: ~p~n", [Request]),
    Reply = ok,
    {reply, Reply, State}.

handle_cast(_Request, State) ->
    {noreply, State}.

handle_info(_Info, State) ->
    {noreply, State}.

terminate(_Reason, _State) ->
    ok.

code_change(_OldVsn, State, _Extra) ->
    {ok, State}.

format_status(Status) ->
    Status.

%%%===================================================================
%%% Internal functions
%%%===================================================================
set_started(S) ->
    gen_server:call(?MODULE, {set_started, S}).

put(Key, Value) ->
    gen_server:call(?MODULE, {put, Key, Value}).

get(Key) ->
    gen_server:call(?MODULE, {get, Key}).

get_all() ->
    gen_server:call(?MODULE, get_all).
