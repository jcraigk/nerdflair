## Stage 1: Short display names
**Goal**: Built-in and connector names shown short: claude-in-chrome as Chrome, "Google X" and "Claude X" connectors without the prefix
**Success Criteria**: Status line reads `Chrome`, `Docs`, `Sheets` instead of `claude-in-chrome`, `Claude Docs`, `Google Sheets`; local and plugin server names untouched
**Tests**: test_renderer_mcp_display_names_shortened
**Status**: Complete

## Stage 2: Order by source
**Goal**: Local servers first, then plugin servers, then claude.ai connectors, then built-ins; alphabetical within each
**Success Criteria**: Truncation hides connectors and built-ins before project servers
**Tests**: test_renderer_mcp_ordered_by_source
**Status**: Complete

## Stage 3: Group by source with glyphs
**Goal**: Each source rendered as its own group with its own glyph, groups separated by two spaces
**Success Criteria**: Expanded and truncated variants both grouped; a fully hidden group shows no glyph
**Tests**: test_renderer_mcp_grouped_by_source, test_renderer_mcp_truncation_keeps_groups
**Status**: Complete

## Stage 4: Connector staleness
**Goal**: Connectors listed in ~/.claude/mcp-needs-auth-cache.json shown dimmed at the end when the list fits, dropped (uncounted) first when it does not
**Tests**: test_renderer_mcp_needs_auth_connector_dimmed_when_room, test_renderer_mcp_needs_auth_connector_dropped_first
**Status**: Complete

## Stage 5: User aliases and hide list
**Goal**: `mcp-alias <name> <display>`, `mcp-hide <name>`, `mcp-show <name>` configurator commands stored in state.json
**Status**: In Progress
