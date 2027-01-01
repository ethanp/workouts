# Program

The mix explains what each kind looks after. It carries no timetable. Use the sections below it to change the context for future requests. A new preference does not rewrite a workout already built.

## Give the coach context

- **Goals** have a title, category, priority (1 is highest) and optional description. Tap one to read all of it in a bottom sheet, then edit, mark achieved, archive, reactivate when offered or delete. Only active targets qualify for [Strength goal comparisons](RULES.md#progress-verdicts).
- **Background** holds categorized notes, general or linked to a goal. Tap a note to read all of it in a bottom sheet, then edit, archive, reactivate or delete it. Active notes go to the coach. Avoid and injury notes are explicit restrictions in the instructions to the coach. They are free text, so check the result yourself.
- **Influences** describe coaches or approaches and their principles. Enter them by hand or generate or revise the description and principles with AI. Review the fields before saving. Selected influences shape exercise instructions.
- **Locations** pair a name with equipment. List bells and clubs with their weights and units so the coach can choose among actual loads. Edit a place or swipe to delete it. See [how a place is chosen](RULES.md#what-is-due).

The coach can receive your request, goals with their priorities, cardio points for the past seven days, background, influences, location, exercise and template information and recent lifting evidence. A request needs a connection. Reviewing saved information and logging local work can continue without a coach response.

## Templates

Create Template takes a name and optional goal. It starts empty. Open a saved template, expand blocks to inspect rounds and prescriptions, and adjust warm-ups there to change the reusable plan. Start is unavailable while another session is active. For full block and exercise authoring use the Mac tools below.

Swipe a template away and confirm to delete it. Cancelling keeps it. Deleting the target of Today clears the selection. Recorded sessions remain. For one-day changes use [Today review](WORKFLOWS.md#change-this-plan).

## Exercises

Inspect the modality and set measurements. Tap a row to see why the movement belongs when an explanation is available. Correct the muscle group or how the sides are worked (Both together, Alternating sides, One side at a time) in place. Both changes save immediately. There is no add button in this section. A reused library name carries its existing setup into a new plan. A hand-picked exercise keeps any supplied sets. Otherwise it borrows the latest session plan, then the latest template plan if needed. Borrowed loads land on weights the equipment has, as [generated ones](RULES.md#next-weight) do. With neither, it starts at two sets of eight reps or two 30-second holds, with 60 seconds rest unless specified. These are planned numbers. Actual logs separately inform starting loads.

## Outside the app

With the configured Mac app open, an authorized agent can access the same records locally. Writes sync to other devices.

- List, add, edit or delete exercises. A template or session using an exercise prevents deletion.
- List or read templates, create one, replace its contents while keeping its identity, delete it or apply ordered edits. A partial edit can add, adjust, swap, remove or move work. If an operation fails the batch does not take effect. Each exercise needs explicit rest and reps or time. Supply individual sets for ramps or warm-ups.
- Read the session in progress and swap one of its blocks, such as a gym block for its home version. The change reaches every device. An exercise with logged sets stays, first in the block and cut to the sets done, so nothing recorded is lost. The clock, the other blocks and the template stay as they are. A repeated block changes in every round. A round with logged sets cannot be removed, and rounds can be added only to the last block. Agents cannot start, finish or discard a session or log a set.
- Read, clear or set Today. Setting requires an existing template and the person's nonblank request. This selects a plan without starting a session. Changing the referenced template can change Today until the first Today edit separates them.
- List, add, rewrite, recategorize, archive or bring back background notes. Agents cannot delete one.
- Read, in one call, everything the coach is given for a request: exclusions, places, suggested loads, health log, cardio, today's run, sessions, goals by priority, influences and library. This asks the coach for no session and changes nothing. Working out today's run can ask the coach [about running](RUNNING.md#who-decides).
- Inspect the database structure and run a single read-only query. This does not provide general write access.
