# Kalkune

The multiplayer first-person game "Stranger Kalkūni" (before: "Kalkūnes iela 16") on Godot 4.7, for the browser. The first version is
[kalkune-16](https://github.com/edgarMeinart/kalkune-16) (three.js). The state of the port: [docs/parity.md](docs/parity.md).

```sh
tools/models.mjs pull     # the models of models.lock.json, from the GitHub release (needs gh and bun)
tools/build.sh            # build/web
python3 -m http.server -d build/web 8080
```

Needs Godot 4.7.2 (`godot`) with its web export templates, and Bun. `tools/check.sh` runs the checks.
The game runs on the [Godot Engine](https://godotengine.org) ([MIT licence](https://godotengine.org/license), © Juan Linietsky, Ariel Manzur and the contributors of Godot).
The licences of the models and the sounds are in the files `LICENSE*` of the model archive.
[docs/mcp.md](docs/mcp.md): the tools for AI agents (live server, event log, test rooms, bots).
