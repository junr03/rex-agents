# Agents for Rex

This project helps a user find a coding agent and return to the exact place where it is running.

## Language

**Agents**:
The project that helps users find and return to **agent sessions**.
_Avoid_: Agent Navigator, Command Center

**Agents block**:
The Rex pane where users browse **agent sessions** and **jump** to their **terminal blocks**.

**Listener**:
The part of **Agents** that observes conversation identities even while the **Agents block** is closed.

**Agent session**:
A conversation or run with a coding agent. A conversation can outlive its **terminal block** and resume in another one.
_Avoid_: Session alone

**Tag**:
A user-defined label on an **agent session**. A conversation can have several tags, and adding or removing one has no effect on whether the conversation is saved or archived.

**Parked**:
An **agent session** that is neither active nor archived. An idle agent still running in a **terminal block** is active.
_Avoid_: Minimized, saved

**Archived**:
An **agent session** the coding agent has set aside from its ordinary history. Its **tags** remain associated with it if it returns to that history.

**Resume**:
Continue an existing **agent session** using the coding agent that owns the conversation. A **jump** focuses an existing **terminal block**.

**Rex session**:
A workspace on a **Rex server** that contains one or more **tabs**.

**Tab**:
A view within a **Rex session** that can contain several panes.
_Avoid_: App window

**Terminal block**:
The pane where an **agent session** runs and receives keyboard input.

**Rex server**:
The service that owns a **Rex session** and its layout.

**Execution host**:
The machine running the coding agent. It can differ from the machine that owns the **Rex session**.

**Rex client**:
The app a person uses to view and interact with **Rex sessions**.

**Jump**:
A change of focus in the **Rex client** where the user pressed Enter. The destination is the existing **terminal block** in its own **tab** and **Rex session**.

**Return**:
A change of focus back to an existing **Agents block** from elsewhere in the **Rex client**.

**Detached block**:
A block that belongs to a **Rex session** but has no **tab**. It has no destination for a **jump** until placed in a tab.

**Minimized block**:
A block in a minimized floating layer that still belongs to a **tab**.

**Program status**:
A program's report of its current state in a **terminal block**. A program and its workers can report different states in the same pane.

**Status record**:
The latest **program status** for one activity in a **terminal block**. The root record describes the main activity and child records describe related activities, which can include tasks or workers.

**Agent session name**:
The name the coding agent gives a conversation. A **status record** can have a task title distinct from the conversation name.
_Avoid_: Terminal title, tab name

**Awaiting input**:
The agent needs an answer, permission, authentication or another user action to continue. An idle agent is ready for a new instruction.
