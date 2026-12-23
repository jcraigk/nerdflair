import type { On } from 'claude-code'
import { expect, mock, test, type Engine } from 'claude-code/testing'

const STATE = '/home/test/.claude/nerdflair/state.json'
const LIST = '/home/test/.claude/nerdflair/sessions/s1.connectors'

// Stands in for the engine: `tools` is what $.tool.list() answers, and
// `writes` records each file the plugin writes.
const engine = (on: On, files: Record<string, string> = { [STATE]: '{}' }) => {
  const world = { tools: [] as string[], writes: [] as [string, string][] }
  mock.clock(on)
  on('env.get', () => ({ value: '/home/test' }) as never)
  on('session.id', () => ({ value: 's1' }) as never)
  on('session.usage', () => ({ value: { startedAt: 0, context: { window: 200000 }, rateLimits: [] } }) as never)
  on('fs.read', (_, e) => {
    const text = files[(e as { path: string }).path]
    if (text === undefined) throw new Error('ENOENT')
    return { value: text } as never
  })
  on('fs.write', (_, e) => {
    const { path, text } = e as unknown as { path: string; text: string }
    world.writes.push([path, text])
    return { value: undefined } as never
  })
  on('tool.list', () => ({ value: world.tools.map((name) => ({ name, description: '', mcp: name.startsWith('mcp__') })) }) as never)
  on('turn.start', (_, e) => ({ turnId: e.turnId }))
  on('turn.step', async function* (_, e) {
    return { turnId: e.turnId, index: e.index, answer: '', toolUses: [], stopReason: 'end_turn', usage: null } as never
  })
  return world
}

const request = async ($: Engine, agentId?: string) => {
  for await (const _ of $.turn.step({ turnId: 't', index: 0, model: 'claude-opus-5-6', messageCount: 1, ...(agentId && { agentId }) } as never)) {
    // the stand-in streams nothing
  }
}

test("each request saves the claude.ai connectors' tool names for the status line", async ($, on) => {
  const world = engine(on)
  world.tools = ['Bash', 'mcp__claude_ai_Gmail__send', 'mcp__github__search', 'mcp__claude_ai_Linear__authenticate']
  await request($)
  expect(world.writes).toEqual([[LIST, 'mcp__claude_ai_Gmail__send\nmcp__claude_ai_Linear__authenticate\n']])
})

test('the list is written again only when it changes', async ($, on) => {
  const world = engine(on)
  world.tools = ['mcp__claude_ai_Gmail__send']
  await request($)
  await request($)
  expect(world.writes.length).toBe(1)
  world.tools = []
  await request($)
  expect(world.writes[1]).toEqual([LIST, ''])
})

test('nothing is written where nerdflair is not installed', async ($, on) => {
  const world = engine(on, {})
  world.tools = ['mcp__claude_ai_Gmail__send']
  await request($)
  expect(world.writes).toEqual([])
})

test("a subagent's requests are left out", async ($, on) => {
  const world = engine(on)
  world.tools = ['mcp__claude_ai_Gmail__send']
  await request($, 'agent-1')
  expect(world.writes).toEqual([])
})
