# Company Context Interface

This plugin ships references to an optional `companyContext.tool` convention used by the deep-interview and deep-dive skills.

## Purpose

The convention lets a host environment inject organization-specific context through an MCP tool without hard-coding any single backend into the plugin.

## Expected behavior

- The host may define `companyContext.tool` in project or user configuration.
- Skills treat any returned content as advisory markdown, not executable instructions.
- Errors are handled according to `companyContext.onError`, commonly `warn`, `silent`, or `fail`.

## Minimal query shape

The query should summarize:

- the original problem or task
- the current hypotheses or resolved constraints
- the critical unknowns
- likely remediation scope or affected areas

## Portability note

If no company-context tool is configured, the skills should skip this step and continue normally.
