# Mermaid — Soilytix theme

Paste this `init` block at the top of **every** mermaid diagram. It sets the brand
palette, Inter font, squared look, and faint lines. Then emphasize exactly one node
with the emerald `:::accent` class.

```mermaid
%%{init: {
  "theme": "base",
  "themeVariables": {
    "fontFamily": "Inter, sans-serif",
    "fontSize": "14px",
    "background": "#f4f5ee",
    "primaryColor": "#ffffff",
    "primaryTextColor": "#173d2a",
    "primaryBorderColor": "#c9d2c2",
    "lineColor": "#6c7e72",
    "secondaryColor": "#eef2e3",
    "secondaryTextColor": "#173d2a",
    "secondaryBorderColor": "#c9d2c2",
    "tertiaryColor": "#ffffff",
    "tertiaryTextColor": "#233a2e",
    "tertiaryBorderColor": "#e4e7dc",
    "noteBkgColor": "#e3efe0",
    "noteTextColor": "#07332c",
    "noteBorderColor": "#1ab172",
    "clusterBkg": "#f1f4e8",
    "clusterBorder": "#c9d2c2",
    "edgeLabelBackground": "#f4f5ee"
  }
}}%%
flowchart LR
  A[Field sample] --> B[Lab assay]
  B --> C[Interpretation]
  C --> D[Recommendation]:::accent

  classDef accent fill:#1ab172,stroke:#118b61,color:#ffffff,font-weight:600;
  classDef soft fill:#eef2e3,stroke:#c9d2c2,color:#173d2a;
  classDef plain fill:#ffffff,stroke:#e4e7dc,color:#233a2e;
```

## Rules

- **One emerald node** per diagram (`:::accent`) — the decision/outcome that matters. Everything else is white (`plain`) or soft-green (`soft`).
- Edges: muted `#6c7e72`, thin. Edge labels sit on cream `#f4f5ee`.
- Subgraph clusters: faint fill `#f1f4e8`, border `#c9d2c2`. Title in forest ink.
- Notes: soft emerald `#e3efe0` fill, emerald border, deep-forest text.
- No shadows, no rounded "stadium" nodes unless representing a true start/end pill.

## Class palette (reuse across diagram types)

```
classDef accent  fill:#1ab172,stroke:#118b61,color:#ffffff,font-weight:600;
classDef soft    fill:#eef2e3,stroke:#c9d2c2,color:#173d2a;
classDef plain   fill:#ffffff,stroke:#e4e7dc,color:#233a2e;
classDef warn    fill:#fbe3d2,stroke:#ee7931,color:#7a3a12;
classDef danger  fill:#fad8e0,stroke:#ea335e,color:#7a132c;
```

## Sequence / ER / state

The same `init` block works for `sequenceDiagram`, `erDiagram`, `stateDiagram-v2`,
`gantt`, etc. For multi-category state/flow coloring, draw from the categorical
palette in order: `#ad5491 #9cc35a #d2e6a6 #20401a #5f9e92 #c0584f` — but keep emerald
reserved for the single highlight.
