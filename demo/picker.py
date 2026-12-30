"""Exercise Rex's terminal picker on the disposable Agents block."""

from client import wait_for


def explore(client, origin, call, screen, show, type_keys, mode):
    def tags():
        row = call("get_selection")["row"]
        assert row["session"] == "Compass"
        return sorted(row.get("tags", []))

    def special(key, char):
        client.send("client.key", session_id=origin, key=dict(
            key=key, action="press", text=char, mods="", consumed_mods="",
            unshifted_codepoint=ord(char), composing=False,
        ))
        client.receive("client.key")

    def opened(marker):
        wait_for(lambda: marker in screen(), True)
        assert "Map keyboard shortcuts" in screen(), screen()

    show("Compass is selected. Four tags are available from Lighthouse.")
    type_keys("v", "v    Pick an existing tag or type a new one")
    opened("Add or remove tag")
    if "enter choose" not in screen():
        assert mode == "picker-fallback", "Expected the native picker on the snapshot"
        type_keys("future work\r", "Inline input on servers without a picker")
        wait_for(tags, ["future work"])
        show("Inline fallback saved the tag.")
        print("Inline fallback verified.")
        return

    assert mode != "picker-fallback"
    show("v    Pick an existing tag or type a new one")
    type_keys("fut", "Filter by typing. Enter chooses the highlighted match.")
    show("Enter    Choose future work", 1.6)
    type_keys("\r", "Apply tag")
    wait_for(tags, ["future work"])
    show("The tag appears on Compass.", 1.5)

    type_keys("v", "v    Reopen the picker")
    opened("Remove")
    show("Assigned tags say Remove. Others say Add.")
    type_keys("weekend", "Type a new tag")
    opened('Use "weekend"')
    show("Enter    Create weekend", 1.5)
    type_keys("\r", "Apply tag")
    wait_for(tags, ["future work", "weekend"])
    show("Both tags now belong to Compass.", 1.5)

    type_keys("m", "m    Edit several existing tags")
    opened("2 selected")
    show("m    Existing tags start checked. Tab toggles a choice.")
    special("tab", "\t")
    opened("3 selected")
    show("Tab    Add design")
    type_keys("fut", "Find future work")
    special("tab", "\t")
    opened("2 selected")
    show("Tab    Remove future work. Enter saves both changes.")
    type_keys("\r", "Save changes")
    wait_for(tags, ["design", "weekend"])
    show("Compass now has design and weekend.", 2.5)

    if mode == "picker-check":
        type_keys("m", "")
        opened("2 selected")
        special("tab", "\t")
        special("escape", "\x1b")
        wait_for(lambda: "Jump" in screen(), True)
        assert tags() == ["design", "weekend"]
        call("resize", columns=52, rows=8)
        wait_for(lambda: len(screen().splitlines()) == 8, True)
        type_keys("v", "")
        opened("Add or remove tag")
        assert "enter choose" not in screen()
        special("escape", "\x1b")
        assert tags() == ["design", "weekend"]
        print("Picker, typed text, multiple selection, cancellation and compact fallback verified.")
