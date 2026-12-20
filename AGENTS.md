# Workouts

The workspace rules (`Active/AGENTS.md`, from `agent-rules/`) govern this app.
These notes cover only what is specific to Workouts.

- Design docs live in `cursor-design-docs/` (app design, watch companion
  health sync).
- `scripts/workouts_mcp.mjs` is the `workouts` MCP server: template CRUD and
  today's workout, proxied to the loopback agent API the macOS app serves
  (`lib/agent_api/`, on `ethan_sync`'s `AgentApiServer`).
