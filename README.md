ha_app
=====

A highly available, consistent 3-node web cluster built with Erlang/OTP, `ra` (Raft Consensus), and the `wade` web framework.

## Project Goal

The primary objective of this project is to provide a stateful web service that survives the crash of any single node without losing data or availability. It demonstrates a robust implementation of the Raft consensus protocol for distributed state management.

## Architecture

- **Web Layer**: `wade` handles HTTP requests and serves the dashboard.
- **Consensus Layer**: `ra` ensures consistent state across the 3 nodes.
- **Management Layer**: `ha_app_bootstrapper` handles node discovery and cluster formation.

### Cluster Topology
- **Node 1**: `node1@127.0.0.1` (Port 8081)
- **Node 2**: `node2@127.0.0.1` (Port 8082)
- **Node 3**: `node3@127.0.0.1` (Port 8083)

## Running the Cluster

To start the 3-node cluster, open three separate terminal windows and run one command in each:

### Node 1
```bash
make run-node1
```

### Node 2
```bash
make run-node2
```

### Node 3
```bash
make run-node3
```

Each command starts an Erlang shell with the appropriate profile, node name, and shared cookie (`foo1234`).

## Development

Build the project using:

```bash
rebar3 compile
```
