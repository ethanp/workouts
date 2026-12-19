import { randomUUID } from 'node:crypto';
import { mkdir, readFile, rename, rm, writeFile } from 'node:fs/promises';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { createInterface } from 'node:readline';

const directory = join(homedir(), 'Library', 'Application Support',
  'me.ethanp.workouts', 'agent-workouts');
const workoutFile = join(directory, 'today.json');
const versions = ['2025-11-25', '2025-06-18', '2025-03-26', '2024-11-05'];

const text = (maxLength) => ({ type: 'string', minLength: 1, maxLength });
const integer = (minimum, maximum) => ({ type: 'integer', minimum, maximum });
const list = (items, minItems, maxItems) => ({ type: 'array', items, minItems, maxItems });
const object = (properties, required = []) => ({
  type: 'object', properties, required, additionalProperties: false,
});

const exercise = {
  ...object({
    name: text(120),
    reps: integer(1, 1000),
    durationSeconds: integer(1, 3600),
    sets: { ...integer(1, 20), default: 1 },
    eachSide: { type: 'boolean', default: false },
    restSeconds: integer(0, 1800),
    weightKg: { type: 'number', minimum: 0, maximum: 1000 },
    equipment: text(160),
    cues: list(text(400), 0, 12),
  }, ['name']),
  oneOf: [{ required: ['reps'] }, { required: ['durationSeconds'] }],
  dependentRequired: { weightKg: ['reps'] },
};

const workoutSchema = object({
  name: text(120),
  goal: text(400),
  notes: text(4000),
  blocks: list(object({
    title: text(120),
    type: {
      type: 'string',
      enum: ['warmup', 'animalFlow', 'strength', 'mobility', 'core', 'conditioning', 'cooldown'],
    },
    targetSeconds: integer(1, 7200),
    exercises: list(exercise, 1, 40),
  }, ['title', 'type', 'targetSeconds', 'exercises']), 1, 16),
}, ['name', 'blocks']);

const tools = [
  {
    name: 'set_todays_workout',
    description: 'Create or replace the draft shown in Workouts → Library → Today’s Workout on this Mac. Uses the Mac’s local date. For each exercise supply reps or durationSeconds per set, and set eachSide for per-side doses. The user previews and starts the session in the app.',
    inputSchema: workoutSchema,
    annotations: { idempotentHint: true, openWorldHint: false },
  },
  {
    name: 'get_todays_workout',
    description: 'Read the workout draft for the Mac’s current local date.',
    inputSchema: object({}),
    annotations: { readOnlyHint: true, openWorldHint: false },
  },
];

function validate(schema, value, path) {
  switch (schema.type) {
    case 'object':
      return validateObject(schema, value, path);
    case 'array':
      if (!Array.isArray(value) || value.length < schema.minItems || value.length > schema.maxItems) {
        throw new Error(`${path} must have ${schema.minItems}–${schema.maxItems} items`);
      }
      return value.map((item, index) => validate(schema.items, item, `${path}[${index}]`));
    case 'string': {
      const trimmed = typeof value === 'string' ? value.trim() : '';
      if (schema.enum && !schema.enum.includes(trimmed)) {
        throw new Error(`${path} must be one of ${schema.enum.join(', ')}`);
      }
      if (!trimmed || trimmed.length > (schema.maxLength ?? Infinity)) {
        throw new Error(`${path} must be nonempty text of at most ${schema.maxLength} characters`);
      }
      return trimmed;
    }
    case 'integer':
    case 'number':
      if (!Number.isFinite(value) || (schema.type === 'integer' && !Number.isInteger(value)) ||
          value < schema.minimum || value > schema.maximum) {
        throw new Error(`${path} must be a ${schema.type} from ${schema.minimum} to ${schema.maximum}`);
      }
      return value;
    case 'boolean':
      if (typeof value !== 'boolean') throw new Error(`${path} must be true or false`);
      return value;
  }
}

function validateObject(schema, value, path) {
  if (value === null || typeof value !== 'object' || Array.isArray(value)) {
    throw new Error(`${path} must be an object`);
  }
  for (const key of Object.keys(value)) {
    if (!Object.hasOwn(schema.properties, key)) throw new Error(`${path}.${key} is unknown`);
  }
  for (const key of schema.required) {
    if (!Object.hasOwn(value, key)) throw new Error(`${path}.${key} is required`);
  }
  if (schema.oneOf && Number(Object.hasOwn(value, 'reps')) + Number(Object.hasOwn(value, 'durationSeconds')) !== 1) {
    throw new Error(`${path} requires exactly one of reps and durationSeconds`);
  }
  if (Object.hasOwn(value, 'weightKg') && !Object.hasOwn(value, 'reps')) {
    throw new Error(`${path}.weightKg requires reps`);
  }
  return Object.fromEntries(Object.entries(schema.properties).flatMap(([key, property]) => {
    if (Object.hasOwn(value, key)) return [[key, validate(property, value[key], `${path}.${key}`)]];
    return property.default === undefined ? [] : [[key, property.default]];
  }));
}

function localDate() {
  const now = new Date();
  return [now.getFullYear(), now.getMonth() + 1, now.getDate()]
    .map((part) => String(part).padStart(2, '0')).join('-');
}

async function readWorkout(date) {
  try {
    const draft = JSON.parse(await readFile(workoutFile, 'utf8'));
    return draft?.version === 1 && draft.date === date ? draft : null;
  } catch (error) {
    if (error.code === 'ENOENT' || error instanceof SyntaxError) return null;
    throw error;
  }
}

async function saveWorkout(date, workout) {
  for (const [index, block] of workout.blocks.entries()) {
    const names = new Set(block.exercises.map(({ name }) => name));
    if (names.size !== block.exercises.length) {
      throw new Error(`blocks[${index}] must use distinct exercise names. Use sets for repeated doses.`);
    }
  }
  const existing = await readWorkout(date);
  if (existing && JSON.stringify(existing.workout) === JSON.stringify(workout)) return existing;
  const draft = { version: 1, date, id: randomUUID(), workout };
  await mkdir(directory, { recursive: true, mode: 0o700 });
  const temporaryFile = join(directory, `.${draft.id}.json`);
  try {
    await writeFile(temporaryFile, JSON.stringify(draft), { flag: 'wx', mode: 0o600 });
    await rename(temporaryFile, workoutFile);
  } finally {
    await rm(temporaryFile, { force: true });
  }
  return draft;
}

async function callTool(params) {
  try {
    const tool = tools.find(({ name }) => name === params?.name);
    if (!tool) throw new Error('Unknown Workouts tool');
    const args = params.arguments === undefined ? {} : params.arguments;
    const workout = validate(tool.inputSchema, args, 'arguments');
    const date = localDate();
    const draft = tool.name === 'set_todays_workout'
      ? await saveWorkout(date, workout)
      : await readWorkout(date);
    const structuredContent = { date, draft };
    return {
      structuredContent,
      content: [{ type: 'text', text: JSON.stringify(structuredContent) }],
    };
  } catch (error) {
    return { isError: true, content: [{ type: 'text', text: error.message }] };
  }
}

function send(message) {
  process.stdout.write(JSON.stringify({ jsonrpc: '2.0', ...message }) + '\n');
}

async function respond(line) {
  let request;
  try {
    request = JSON.parse(line);
  } catch {
    send({ id: null, error: { code: -32700, message: 'Parse error' } });
    return;
  }
  if (request?.jsonrpc !== '2.0' || typeof request.method !== 'string') {
    send({ id: request?.id ?? null, error: { code: -32600, message: 'Invalid request' } });
    return;
  }
  if (request.id === undefined) return;
  const { id, method, params } = request;
  switch (method) {
    case 'initialize':
      send({ id, result: {
        protocolVersion: versions.includes(params?.protocolVersion) ? params.protocolVersion : versions[0],
        capabilities: { tools: {} },
        serverInfo: { name: 'workouts', version: '1.0.0' },
      } });
      break;
    case 'ping':
      send({ id, result: {} });
      break;
    case 'tools/list':
      send({ id, result: { tools } });
      break;
    case 'tools/call':
      send({ id, result: await callTool(params) });
      break;
    default:
      send({ id, error: { code: -32601, message: 'Method not found' } });
  }
}

for await (const line of createInterface({ input: process.stdin, crlfDelay: Infinity })) {
  await respond(line);
}
