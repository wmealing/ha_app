-module(my_kv_machine).
-behaviour(ra_machine).

-export([init/1, apply/3, state_enter/2, take_snapshot/1, load_snapshot/2]).

%% 1. Initialize the state
%% This is what the machine looks like when it first boots.
init(#{nodes := Nodes}) ->
    #{data => #{}, last_update => undefined, members => Nodes}.

%% 2. The Apply Function (The "Commit" Logic)
%% This is called ONLY when a majority (2/3) of nodes have agreed.
apply(_Meta, {state_query, members}, State = #{members := Nodes}) ->
    {State, Nodes, []};

apply(_Meta, {put, Key, Value}, State = #{data := D}) ->
    NewData = maps:put(Key, Value, D),
    NewState = State#{data => NewData, last_update => Key},
    %% Return: {NewState, ReplyToUser, Effects}
    {NewState, ok, []};

apply(_Meta, {get, Key}, State = #{data := D}) ->
    Reply = maps:get(Key, D, undefined),
    {State, Reply, []};

apply(_Meta, get_all, State = #{data := D}) ->
    {State, D, []}.

%% 3. Leader Promotion Effect
%% This is a special ra_machine callback. 
%% It triggers when a node changes its role (e.g., becomes Leader).
state_enter(leader, _State) ->
    [];
state_enter(_OtherRole, _State) ->
    [].

%% 4. Snapshotting (The "Recovery" Logic)
%% Used when a node rejoins and needs the "cliff notes" version of the log.
take_snapshot(State) ->
    State.

load_snapshot(_Config, State) ->
    State.
