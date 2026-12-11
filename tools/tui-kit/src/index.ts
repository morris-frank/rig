/**
 * tui-kit: what every tool in this repo shares, so each tool is only its data and its actions.
 * Read ../README.md before building on it: the conventions there are the point, the code follows.
 *
 *   cli.ts     the CLI contract: cli() args + help, die/EXIT, say.*, paint.*, spin, capture/exec/inherit, copy, emitJson
 *   theme.ts   colour roles, chunk/styled, fit/pad, matchKey/keyLabel, fuzzy, ansiToStyled
 *   list.ts    ListView (tinted ▌ selection, wheel, click) and Footer (legend, flash, sprout spinner)
 *   app.ts     PickerApp: the one full-screen shape (filter, list, preview, actions, modals, help)
 *   inline.ts  confirm / choose / input for linear tools, drawn under the scrollback
 *   proc.ts    outside (hand the terminal over and come back), teardown
 */
export * from "@opentui/core";
export * from "./cli";
export { capture } from "./cli"; // @opentui/core also exports a `capture`
export * from "./theme";
export * from "./list";
export * from "./proc";
export { PickerApp, firstLine, type Action, type PickerSpec } from "./app";
export * as ask from "./inline";
