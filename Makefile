
COOKIE=foo1234

run-node%:
	rebar3 as node$* shell --name node$*@127.0.0.1 --setcookie $(COOKIE)
