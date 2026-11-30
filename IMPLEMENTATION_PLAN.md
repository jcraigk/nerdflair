## Stage 1: Short display names
**Goal**: Built-in and connector names shown short: claude-in-chrome as Chrome, "Google X" and "Claude X" connectors without the prefix
**Success Criteria**: Status line reads `Chrome`, `Docs`, `Sheets` instead of `claude-in-chrome`, `Claude Docs`, `Google Sheets`; local and plugin server names untouched
**Tests**: test_renderer_mcp_display_names_shortened
**Status**: Complete

## Stage 2: Order by source
**Goal**: Local servers first, then plugin servers, then claude.ai connectors, then built-ins; alphabetical within each
**Success Criteria**: Truncation hides connectors and built-ins before project servers
**Tests**: test_renderer_mcp_ordered_by_source
**Status**: In Progress

## Stage 3: Group by source with glyphs
**Goal**: Each source rendered as its own group with its own glyph, groups joined by " · "
**Success Criteria**: Expanded and truncated variants both grouped; a fully hidden group shows no glyph
**Tests**: test_renderer_mcp_grouped_by_source, test_renderer_mcp_truncation_keeps_groups
**Status**: Not Started

## Stage 4: Connector staleness
**Goal**: Connectors from claudeAiMcpEverConnected shown in a way that does not claim they are live
**Status**: Not Started

## Stage 5: User aliases and hide list
**Goal**: NerdFlair setting mapping server names to display names, or to null to hide them
**Status**: Not Started
