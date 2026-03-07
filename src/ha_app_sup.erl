%%%-------------------------------------------------------------------
%% @doc ha_app top level supervisor.
%% @end
%%%-------------------------------------------------------------------

-module(ha_app_sup).

-behaviour(supervisor).

-export([start_link/0]).

-export([init/1]).

-define(SERVER, ?MODULE).

start_link() ->
    supervisor:start_link({local, ?SERVER}, ?MODULE, []).

init([]) ->
    Port = application:get_env(wade, port, 8080),

    WadeSupSpec = #{
        id => wade_sup,
        start => {wade_sup, start_link, [Port]},
        restart => permanent,
        shutdown => infinity,
        type => supervisor,
        modules => [wade_sup]
    },

    ClUpdateSpec = #{
        id => cl_update,
        start => {cl_update, start_link, []},
        restart => permanent,
        shutdown => 5000,
        type => worker,
        modules => [cl_update]
    },

    BootstrapperSpec = #{
        id => ha_app_bootstrapper,
        start => {ha_app_bootstrapper, start_link, []},
        restart => permanent,
        shutdown => 5000,
        type => worker,
        modules => [ha_app_bootstrapper]
    },

    WadeHandlerSpec = #{
        id => wade_raft_handler,
        start => {wade_raft_handler, start_link, []},
        restart => permanent,
        shutdown => 5000,
        type => worker,
        modules => [wade_raft_handler]
    },

    {ok, {#{strategy => one_for_all, intensity => 5, period => 10}, [WadeSupSpec, ClUpdateSpec, BootstrapperSpec, WadeHandlerSpec]}}.


