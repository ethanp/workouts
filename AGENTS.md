# Workouts

The workspace rules (`Active/AGENTS.md`, from `agent-rules/`) govern this app.
These notes cover only what is specific to Workouts.

- Design docs live in `cursor-design-docs/` (app design, watch companion
  health sync).
- `scripts/workouts_mcp.mjs` is the `workouts` MCP server: template CRUD and
  today's workout, proxied to the loopback agent API the macOS app serves
  (`lib/agent_api/`, on `ethan_sync`'s `AgentApiServer`).
- `allExercisesProvider` (revision) and `sessionHistoryProvider` (watch stream)
  already re-read after a local write. Do not `ref.invalidate` them.
- Requests to this app's PostgREST go through `postgrestClientProvider`, which
  signs them in. Never call it with a bare `http` client.
- What hurts lives in Health. This app stores no complaints and no avoid list:
  `healthLogProvider` reads Health's server (keeping a copy for offline) with
  the read-only `HEALTH_READ_ONLY_TOKEN`, never Health's own secret, and
  the coach judges from it. Do not add a question or a name filter here.

## Planning a workout

Whenever Ethan asks for a workout or what to train, follow the
[plan-workout skill](.claude/skills/plan-workout/SKILL.md). Goals in priority
order decide the session; how the body feels only adjusts it.

## Avoid CupertinoSearchTextField

Do not use `CupertinoSearchTextField` in this app.

Runtime debugging showed that adding `CupertinoSearchTextField` to
`Library > Exercises` caused the simulator UI to appear frozen. Removing it
restored post-frame liveness, pointer delivery, scrolling, and segment changes.

Prefer Material search:

```dart
// ❌ BAD
CupertinoSearchTextField(
  placeholder: 'Search exercises',
  onChanged: onSearchChanged,
)

// ✅ GOOD
TextField(
  decoration: const InputDecoration(
    hintText: 'Search exercises',
    prefixIcon: Icon(Icons.search),
  ),
  onChanged: onSearchChanged,
)
```

If search is nonessential, prefer a static count/header over adding a risky
search field.

## Product guide

Use the [product-spec skill](../../agent-rules/skills/product-spec/SKILL.md)
for every behavioral change and product-doc revision. Start at the
[Workouts guide](docs/product/PRODUCT.md). Keep examples and captures fictional.
