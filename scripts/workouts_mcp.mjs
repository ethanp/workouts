#!/usr/bin/env node
// Stdio MCP server for Workouts library exercises, template CRUD and today's
// workout, proxied to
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
    muscleGroup: { type: 'string', enum: ['arms', 'back', 'calvesAndFeet', 'chest', 'core', 'legs', 'neck', 'shoulders', 'other'], description: 'Main muscle group trained; decides which exercises are offered as replacements. Give it for every new exercise. Use other for cardio and breathing.' },
    equipment: text(160),
    cues: list(text(400), 0, 12),
    trainingKind: {
      type: 'string',
      enum: ['gymStrength', 'kettlebellFunctional', 'heavyClub', 'pilatesBall', 'chiGongMobility'],
      description: 'Which part of the training mix this counts toward. Omit if unsure; a stored one is kept.',
    },
    looksAfter: {
      ...list({
        type: 'string',
        enum: ['legStrength', 'pushStrength', 'pullStrength', 'core', 'balance', 'agility', 'rotation', 'shoulders', 'spine', 'posture', 'hips', 'ankles', 'calm'],
      }, 0, 13),
      description: 'What the exercise looks after in the body.',
    },
  }, ['name', 'restSeconds']),
};

const { modality, muscleGroup, trainingKind, looksAfter, eachSide, equipment, cues } = exercise.properties;
const libraryDetails = {
  modality: { ...modality, description: 'Defaults to reps. Use hold for static stretches, breath for breathing work.' },
  setMetricsStyle: {
    type: 'string',
    enum: ['repsOnly', 'repsAndWeight', 'durationOnly', 'repsAndDuration'],
    description: 'What is logged per set. Give repsAndWeight for anything loaded (barbell, dumbbell, kettlebell, cable, machine); otherwise it follows from modality.',
  },
  muscleGroup, trainingKind, looksAfter, eachSide, equipment, cues,
  weightStep: { type: 'string', pattern: '^\\d+(\\.\\d+)? ?(kg|lb)$', description: 'How far apart the weights are on the equipment, such as "5 kg" for a metric cable stack or "10 lb". Omit for the usual: 5 lb, or 4 kg for kettlebells.' },
  weightUnit: { type: 'string', enum: ['lb', 'kg'], description: 'Unit its weights are shown in. Omit for lb, or kg for kettlebells.' },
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

const noCardio = 'Never include cardio, Zone 2, post-cardio cooldown or sauna blocks: the Watch records cardio.';

const templateId = object({ templateId: text(64, 'Id from list_templates.') }, ['templateId']);

const changes = {
  type: 'object',
  additionalProperties: true,
  description: 'Only the fields to change. A null value removes an optional field.',
};

const templateEdit = object({
  op: {
    type: 'string',
    enum: [
      'updateTemplate', 'addBlock', 'updateBlock', 'removeBlock',
      'addExercise', 'replaceExercise', 'updateExercise', 'moveExercise', 'removeExercise',
    ],
  },
  block: {
    anyOf: [{ type: 'string' }, { type: 'integer', minimum: 1 }, workout.properties.blocks.items],
    description: 'The block to edit: its title or 1-based number. For addBlock, the full new block.',
  },
  exercise: {
    anyOf: [{ type: 'string' }, exercise],
    description: 'The exercise to edit: its name within the block. For addExercise, the full new exercise.',
  },
  with: { ...exercise, description: 'replaceExercise: the full exercise that takes its place.' },
  changes,
  position: { ...integer(1, 41), description: 'addBlock, addExercise, moveExercise: 1-based position. Omit to append.' },
}, ['op']);

const tools = [
  {
    name: 'list_exercises',
    description: 'List every exercise in the Workouts library with its muscle group, training kind, what it looks after, modality, equipment and cues. An exercise without muscleGroup has not been classified.',
    inputSchema: object({}),
    annotations: { readOnlyHint: true, openWorldHint: false },
    toRequest: () => ['GET', '/exercises'],
  },
  {
    name: 'add_exercises',
    description: 'Add new exercises to the Workouts library, all or none. Call list_exercises first: a name that already exists is refused. Sets, load and rest belong to a template, not here.',
    inputSchema: object({
      exercises: list(object({ name: text(120), ...libraryDetails }, ['name', 'muscleGroup']), 1, 40),
    }, ['exercises']),
    annotations: { openWorldHint: false },
    toRequest: (args) => ['POST', '/exercises', args],
  },
  {
    name: 'edit_exercises',
    description: 'Change library exercises in place, everywhere they are used, all or none: muscle group, training kind, equipment, cues, name and so on. A renamed exercise keeps its history. Only the given fields change; cues and looksAfter are replaced as whole lists. Editing a template does not change these once stored; this does.',
    inputSchema: object({
      edits: list(object({
        exercise: text(120, 'Exact name from list_exercises.'),
        changes: {
          type: 'object',
          additionalProperties: false,
          minProperties: 1,
          properties: { name: text(120, 'A new name.'), ...Object.fromEntries(Object.entries(libraryDetails).map(([field, { default: _, ...schema }]) =>
            [field, field === 'muscleGroup' ? schema : { anyOf: [schema, { type: 'null' }] }])) },
          description: 'Only the fields to change. A null value clears an optional field.',
        },
      }, ['exercise', 'changes']), 1, 100),
    }, ['edits']),
    annotations: { idempotentHint: true, openWorldHint: false },
    toRequest: (args) => ['PATCH', '/exercises', args],
  },
  {
    name: 'delete_exercises',
    description: 'Permanently delete library exercises by exact name, all or none. Only when the person asked. One used by a template or a recorded session is refused; swap it out of the template first.',
    inputSchema: object({ exercises: list(text(120), 1, 100) }, ['exercises']),
    annotations: { destructiveHint: true, openWorldHint: false },
    toRequest: (args) => ['POST', '/exercises/delete', args],
  },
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
    description: 'Create a workout template in the Workouts library. Fill every field you can: each exercise needs restSeconds, and should carry equipment and cues. Library exercises that already exist by name are reused as they are stored.' + ' ' + noCardio,
    inputSchema: workout,
    annotations: { openWorldHint: false },
    toRequest: (args) => ['POST', '/templates', args],
  },
  {
    name: 'update_template',
    description: 'Replace a template with the given content, keeping its id. Read it with get_template first and send the whole workout back with your changes.' + ' ' + noCardio,
    inputSchema: object({ templateId: templateId.properties.templateId, workout }, ['templateId', 'workout']),
    annotations: { idempotentHint: true, openWorldHint: false },
    toRequest: ({ templateId, workout }) => ['PUT', `/templates/${encodeURIComponent(templateId)}`, workout],
  },
  {
    name: 'edit_template',
    description: 'Change part of a template without resending it: swap, add, move, remove or adjust one exercise or block. Operations apply in order and all-or-nothing; the result is returned. Prefer this over update_template for any small change. Ops: updateTemplate {changes: name/goal/notes}; addBlock {block, position?}; updateBlock {block, changes}; removeBlock {block}; addExercise {block, exercise, position?}; replaceExercise {block, exercise: name, with}; updateExercise {block, exercise: name, changes}; moveExercise {block, exercise: name, position}; removeExercise {block, exercise: name}. In updateExercise changes, plannedSets replaces reps/durationSeconds/weightKg/sets and vice versa.' + ' ' + noCardio,
    inputSchema: object({
      templateId: templateId.properties.templateId,
      operations: list(templateEdit, 1, 40),
    }, ['templateId', 'operations']),
    annotations: { openWorldHint: false },
    toRequest: ({ templateId, operations }) => ['PATCH', `/templates/${encodeURIComponent(templateId)}`, { operations }],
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
    description: 'Make an existing template today\'s workout for what the person asked. Call this only when the person has asked for a workout; never on your own, on a schedule or as a default. request must be the person\'s own words about what they are looking for, not your summary or an invented one. Create or find the template first.',
    inputSchema: object({
      templateId: templateId.properties.templateId,
      request: text(1000, 'The person\'s own words about what they are looking for today.'),
      reason: { type: 'string', maxLength: 300, description: 'One plain sentence on why this session, shown with it.' },
    }, ['templateId', 'request']),
    annotations: { idempotentHint: true, openWorldHint: false },
    toRequest: (args) => ['PUT', '/today', args],
  },
  {
    name: 'get_todays_workout',
    description: 'Read which template is today\'s workout, with the request it answers and its reason (template is null when none is chosen for today).',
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
  {
    name: 'query_database',
    description: 'Run one read-only SQL SELECT over the Workouts app database (sessions, set logs, templates, today\'s workout as stored, ...). Returns up to 500 rows as {columns, rows}. Call database_schema first for table and column names.',
    inputSchema: object({
      sql: text(4000, 'One SELECT or WITH statement. Use ? placeholders with params.'),
      params: { type: 'array', items: {}, maxItems: 50, description: 'Values for ? placeholders.' },
    }, ['sql']),
    annotations: { readOnlyHint: true, openWorldHint: false },
    toRequest: (args) => ['POST', '/query', args],
  },
  {
    name: 'database_schema',
    description: 'List every Workouts database table with its column names.',
    inputSchema: object({}),
    annotations: { readOnlyHint: true, openWorldHint: false },
    toRequest: () => ['GET', '/schema'],
  },
];

runAgentApiMcpServer({
  serverName: 'workouts',
  version: '3.0.0',
  instructions: 'The person\'s Workouts library, templates and today\'s workout, in the running Workouts macOS app. ' +
    'Set today\'s workout only when they ask for one. For a small template change use edit_template, not update_template.',
  appRoot: join(dirname(fileURLToPath(import.meta.url)), '..'),
  // The app is sandboxed but may write this one folder (entitlement), so the
  // port file sits at a fixed, ordinary path.
  portFilePath: join(homedir(), 'Library', 'Application Support',
    'me.ethanp.workouts', 'agent_api_port'),
  defaultPort: 8793,
  tools,
});
