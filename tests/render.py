"""Exercise layout with Rex's actual cell measurements and a disposable block."""

from shutil import copyfile

from client import cli, flavor, local, wait_for_agents, work

copyfile("tests/render.lua", work / "fixture.lua")
(work / "server.lua").write_text(f'rex.plugin({{name="{flavor}",module="fixture"}})\n')
cli(local, "config", "reload")
wait_for_agents(local)
session = cli(local, "new", "--shell=none", "--", "cat")
block = cli(local, "block", "new", "-s", session, flavor)
cli(local, "block", "call", "-s", session, "-b", block, "check")
