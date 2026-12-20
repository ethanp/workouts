#!/usr/bin/env node
// Stdio MCP server for Workouts template CRUD and today's workout, proxied to
// the loopback agent API the macOS app serves (lib/agent_api/). The server
// itself is ethan_sync's shared proxy; this file declares the Workouts tools.
import { homedir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { runAgentApiMcpServer } from '../../ethan_sync/scripts/agent_api_mcp.mjs';

const text = (maxLength, description) => ({ type: 'string', minLength: 1, maxLength, description });
const integer = (minimum, maximum, description) => ({ type: 'integer', minimum, maximum, description });
const list = (items, minItems, maxItems) => ({ type: 'array', items, minItems, maxItems });
const object = (properties, required = []) => ({
  type: 'object', properties, required, additionalProperties: false,
});

const setDose = {
  reps: integer(1, 1000, 'Repetitions per set. Give reps or durationSeconds, never both.'),
  durationSeconds: integer(1, 3600, 'Seconds per set for a hold or timed interval.'),
  weightKg: { type: 'number', minimum: 0, maximum: 1000, description: 'Load in kilograms; rep-based only.' },
};

const exercise = {
  ...object({
    name: text(120),
    ...setDose,
    sets: { ...integer(1, 20), default: 1, description: 'Identical sets. Use plannedSets instead when sets differ.' },
    plannedSets: {
      ...list(object({
        type: { type: 'string', enum: ['warmup', 'working'], default: 'working' },
        ...setDose,
      }), 1, 20),
      description: 'Sets that differ (warmup sets, ramping load). Replaces reps/durationSeconds/weightKg/sets.',
    },
    eachSide: { type: 'boolean', default: false, description: 'Each set is done once per side.' },
    restSeconds: integer(0, 1800, 'REQUIRED. Rest after each set, and before the next exercise. Use 0 only for a deliberate continuous flow; otherwise typically 30-90 for strength, 10-20 for mobility holds, 15-30 for mobility drills.'),
    setupSeconds: integer(0, 600, 'Time to get into position or set equipment before the first set.'),
    modality: { type: 'string', enum: ['reps', 'timed', 'hold', 'mobility', 'breath'], description: 'Defaults to reps, or timed when durationSeconds is given. Use hold for static stretches, breath for breathing work.' },
    equipment: text(160),
    cues: list(text(400), 0, 12),
  }, ['name', 'restSeconds']),
};

const workout = object({
  name: text(120),
  goal: text(400),
  notes: text(4000),
  blocks: list(object({
    title: text(120),
    type: {
      type: 'string',
      enum: ['warmup', 'animalFlow', 'strength', 'mobility', 'core', 'conditioning', 'cooldown'],
    },
    targetSeconds: integer(1, 7200, 'Planned time for the block, including rest.'),
    description: text(1000),
    rounds: { ...integer(1, 20), default: 1 },
    exercises: list(exercise, 1, 40),
  }, ['title', 'type', 'targetSeconds', 'exercises']), 1, 16),
}, ['name', 'blocks']);

const templateId = object({ templateId: text(64, 'Id from list_templates.') }, ['templateId']);

const tools = [
  {
    name: 'list_templates',
    description: 'List workout templates in the Workouts library: id, name, goal, block and exercise counts, minutes.',
    inputSchema: object({}),
    annotations: { readOnlyHint: true, openWorldHint: false },
    toRequest: () => ['GET', '/templates'],
  },
  {
    name: 'get_template',
    description: 'Read one template in full, in the same shape create_template and update_template accept.',
    inputSchema: templateId,
    annotations: { readOnlyHint: true, openWorldHint: false },
    toRequest: ({ templateId }) => ['GET', `/templates/${encodeURIComponent(templateId)}`],
  },
  {
    name: 'create_template',
    description: 'Create a workout template in the Workouts library. Fill every field you can: each exercise needs restSeconds, and should carry equipment and cues. Library exercises that already exist by name are reused as they are stored.',
    inputSchema: workout,
    annotations: { openWorldHint: false },
    toRequest: (args) => ['POST', '/templates', args],
  },
  {
    name: 'update_template',
    description: 'Replace a template with the given content, keeping its id. Read it with get_template first and send the whole workout back with your changes.',
    inputSchema: object({ templateId: templateId.properties.templateId, workout }, ['templateId', 'workout']),
    annotations: { idempotentHint: true, openWorldHint: false },
    toRequest: ({ templateId, workout }) => ['PUT', `/templates/${encodeURIComponent(templateId)}`, workout],
  },
  {
    name: 'delete_template',
    description: 'Delete a template. Past sessions keep their history. Clears today\'s workout if it pointed here.',
    inputSchema: templateId,
    annotations: { destructiveHint: true, idempotentHint: true, openWorldHint: false },
    toRequest: ({ templateId }) => ['DELETE', `/templates/${encodeURIComponent(templateId)}`],
  },
  {
    name: 'set_todays_workout',
    description: 'Choose which existing template is today\'s workout. It shows under Library -> Today\'s Workout on this Mac. Create or find the template first.',
    inputSchema: templateId,
    annotations: { idempotentHint: true, openWorldHint: false },
    toRequest: (args) => ['PUT', '/today', args],
  },
  {
    name: 'get_todays_workout',
    description: 'Read which template is today\'s workout (null when none is chosen for today).',
    inputSchema: object({}),
    annotations: { readOnlyHint: true, openWorldHint: false },
    toRequest: () => ['GET', '/today'],
  },
  {
    name: 'clear_todays_workout',
    description: 'Clear today\'s workout choice. The template itself stays in the library.',
    inputSchema: object({}),
    annotations: { idempotentHint: true, openWorldHint: false },
    toRequest: () => ['DELETE', '/today'],
  },
];

runAgentApiMcpServer({
  serverName: 'workouts',
  version: '2.0.0',
  appRoot: join(dirname(fileURLToPath(import.meta.url)), '..'),
  // The app is sandboxed but may write this one folder (entitlement), so the
  // port file sits at a fixed, ordinary path.
  portFilePath: join(homedir(), 'Library', 'Application Support',
    'me.ethanp.workouts', 'agent_api_port'),
  defaultPort: 8793,
  tools,
});
