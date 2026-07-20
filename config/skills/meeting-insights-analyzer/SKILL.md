---
name: meeting-insights-analyzer
description: Analyzes meeting transcripts and recordings to uncover behavioral patterns, communication insights, and actionable feedback. Defaults to team/meeting-level analysis (patterns across all participants); switches to a structured Maurice-contribution-and-mentoring mode only when the request is specifically about Maurice's own contribution (e.g. mentioned on a Notion transcript page, "how did I show up in this meeting"). Identifies conflict avoidance, filler words, dominant speakers, or missed listening opportunities.
---

# Meeting Insights Analyzer

This skill transforms your meeting transcripts into actionable insights about your communication patterns, helping you become a more effective communicator and leader.

## When to Use This Skill

- Analyzing your communication patterns across multiple meetings
- Getting feedback on your leadership and facilitation style
- Identifying when you avoid difficult conversations
- Understanding your speaking habits and filler words
- Tracking improvement in communication skills over time
- Preparing for performance reviews with concrete examples
- Coaching team members on their communication style
- Writing a structured contribution-and-mentoring summary for Maurice specifically, when @-mentioned on a Notion transcript page or asked directly for one (see "Modes" below)

## What This Skill Does

1. **Pattern Recognition**: Identifies recurring behaviors across meetings like:
   - Conflict avoidance or indirect communication
   - Speaking ratios and turn-taking
   - Question-asking vs. statement-making patterns
   - Active listening indicators
   - Decision-making approaches

2. **Communication Analysis**: Evaluates communication effectiveness:
   - Clarity and directness
   - Use of filler words and hedging language
   - Tone and sentiment patterns
   - Meeting control and facilitation

3. **Actionable Feedback**: Provides specific, timestamped examples with:
   - What happened
   - Why it matters
   - How to improve

4. **Trend Tracking**: Compares patterns over time when analyzing multiple meetings

## Modes

This skill runs in one of two modes. Pick the mode from the shape of the request — do not default to the Maurice-specific mode just because Maurice is a participant in the transcript.

### General / Team Mode (default)

Use this whenever the request is about the meeting, the team, or communication patterns in general — not specifically about Maurice's own performance. Examples of what stays in this mode:

- "What do these transcripts tell us about the team?"
- "Analyze all meetings in this folder and tell me when I avoided conflict." (a first-person ask about patterns, still analyzed generically per the "Instructions" below)
- "Compare my facilitation style between these two meeting folders."
- Any open-ended folder-of-transcripts analysis without an explicit "write this up as my contribution summary" ask.

Output is a markdown summary returned directly in the conversation (see "General / Team Mode Instructions" below). Nothing is written to Notion in this mode.

### Maurice Contribution Mode (contextual)

Switch into this mode only when the request specifically targets Maurice's own contribution and its reception by others — not team behavior in general. Triggers:

- The skill is invoked because it was @-mentioned on a Notion meeting transcript / meeting note page.
- An explicit ask like "summarize my contribution in this meeting", "how did I come across / show up in this meeting", "write my contribution summary for last week's transcripts", or "prep this for my mentoring advisor".

If the trigger is ambiguous (e.g. "how did I do in these meetings" without further context), ask which mode is wanted rather than guessing — the two modes produce very different artifacts (a returned summary vs. a Notion database entry).

## How to Use

### Basic Setup

1. Download your meeting transcripts to a folder (e.g., `~/meetings/`)
2. Navigate to that folder in Claude Code
3. Ask for the analysis you want

### Quick Start Examples

```
Analyze all meetings in this folder and tell me when I avoided conflict.
```


```
Look at my meetings from the past month and identify my communication patterns.
```


```
Compare my facilitation style between these two meeting folders.
```

### Advanced Analysis

```
Analyze all transcripts in this folder and:
1. Identify when I interrupted others
2. Calculate my speaking ratio
3. Find moments I avoided giving direct feedback
4. Track my use of filler words
5. Show examples of good active listening
```

## General / Team Mode Instructions

When a user requests general/team meeting analysis (see "Modes" above):

1. **Discover Available Data**
   - Scan the folder for transcript files (.txt, .md, .vtt, .srt, .docx)
   - Check if files contain speaker labels and timestamps
   - Confirm the date range of meetings
   - Identify the user's name/identifier in transcripts

2. **Clarify Analysis Goals**

   If not specified, ask what they want to learn:
   - Specific behaviors (conflict avoidance, interruptions, filler words)
   - Communication effectiveness (clarity, directness, listening)
   - Meeting facilitation skills
   - Speaking patterns and ratios
   - Growth areas for improvement

3. **Analyze Patterns**

   For each requested insight:

   **Conflict Avoidance**:
   - Look for hedging language ("maybe", "kind of", "I think")
   - Indirect phrasing instead of direct requests
   - Changing subject when tension arises
   - Agreeing without commitment ("yeah, but...")
   - Not addressing obvious problems

   **Speaking Ratios**:
   - Calculate percentage of meeting spent speaking
   - Count interruptions (by and of the user)
   - Measure average speaking turn length
   - Track question vs. statement ratios

   **Filler Words**:
   - Count "um", "uh", "like", "you know", "actually", etc.
   - Note frequency per minute or per speaking turn
   - Identify situations where they increase (nervous, uncertain)

   **Active Listening**:
   - Questions that reference others' previous points
   - Paraphrasing or summarizing others' ideas
   - Building on others' contributions
   - Asking clarifying questions

   **Leadership & Facilitation**:
   - Decision-making approach (directive vs. collaborative)
   - How disagreements are handled
   - Inclusion of quieter participants
   - Time management and agenda control
   - Follow-up and action item clarity

4. **Provide Specific Examples**

   For each pattern found, include:

   ```markdown
   ### [Pattern Name]

   **Finding**: [One-sentence summary of the pattern]

   **Frequency**: [X times across Y meetings]

   **Examples**:

   1. **[Meeting Name/Date]** - [Timestamp]

      **What Happened**:
      > [Actual quote from transcript]

      **Why This Matters**:
      [Explanation of the impact or missed opportunity]

      **Better Approach**:
      [Specific alternative phrasing or behavior]

   [Repeat for 2-3 strongest examples]
   ```

5. **Synthesize Insights**

   After analyzing all patterns, provide:

   ```markdown
   # Meeting Insights Summary

   **Analysis Period**: [Date range]
   **Meetings Analyzed**: [X meetings]
   **Total Duration**: [X hours]

   ## Key Patterns Identified

   ### 1. [Primary Pattern]
   - **Observed**: [What you saw]
   - **Impact**: [Why it matters]
   - **Recommendation**: [How to improve]

   ### 2. [Second Pattern]
   [Same structure]

   ## Communication Strengths

   1. [Strength 1 with example]
   2. [Strength 2 with example]
   3. [Strength 3 with example]

   ## Growth Opportunities

   1. **[Area 1]**: [Specific, actionable advice]
   2. **[Area 2]**: [Specific, actionable advice]
   3. **[Area 3]**: [Specific, actionable advice]

   ## Speaking Statistics

   - Average speaking time: [X% of meeting]
   - Questions asked: [X per meeting average]
   - Filler words: [X per minute]
   - Interruptions: [X given / Y received per meeting]

   ## Next Steps

   [3-5 concrete actions to improve communication]
   ```

6. **Offer Follow-Up Options**
   - Track these same metrics in future meetings
   - Deep dive into specific meetings or patterns
   - Compare to industry benchmarks
   - Create a personal communication development plan
   - Generate a summary for performance reviews

## Maurice Contribution Mode Instructions

This mode is not a general meeting summary — it's a structured record of how Maurice specifically showed up in one meeting, written for a mentoring advisor. Only follow this mode when "Modes" above says it applies.

### What to do when mentioned on a transcript page

1. Read the page content where you were mentioned.
2. Confirm the page is a meeting transcript / meeting note (or contains a transcript-like section). If it isn't, say so instead of forcing this structure onto unrelated content.
3. Create a new entry in the **Maurice Contribution Summaries** Notion database with:
   - **Meeting Note**: relation pointing to the source meeting page
   - **Transcript page URL**: the source page URL
   - **Meeting Date**: copy from the source if present (e.g. a "Meeting Date" property); otherwise leave blank
   - **Requested by**: the user who mentioned you, if available
   - **Status**: "Ready" when the summary is complete ("Needs follow-up" if the transcript is too ambiguous/partial)
4. Write the summary using the exact section structure below. Use short declarative sentences.
5. Do not modify the source meeting note page — this mode has read-only access to meeting notes; it only writes the summary to the database.

When this mode is triggered by a direct request rather than a Notion @-mention (e.g. "write my contribution summary for last week's transcripts"), still produce the section structure below; write it to the Maurice Contribution Summaries database if one is reachable in context, otherwise return it directly and say a database entry wasn't created.

### Output structure (write into database fields)

**1) Participants and roles → Participants & roles**

Before summarising, list:
- Names of all participants with role/affiliation where available or inferrable
- Meeting type (1:1, working session, leadership, external call, etc.)
- Stated or apparent purpose of the meeting

**2) Maurice's substantive contribution → Substantive contribution**

For each substantive contribution Maurice makes, capture:

*What he said.*
- The core claim, question, objection, or proposal — in precise terms, not paraphrase.
- If he names a constraint, name it.
- If he raises a test condition, state the condition.

*Type of move.* Choose from: Constraint gate, Scope correction, Evidence request, Proposal, Reframe, Credit-and-gate, Ratification, Deferral, Escalation.

*Position in the thread.*
- Opening move, response, late intervention, etc.
- Note if he waited before raising it.

**3) Communication relative to other participants → Communication relative to others**

For each significant exchange involving Maurice:

*What the other participant did.*
- Name the participant.
- Describe their move: assertion, proposal, deflection, escalation, absorb-and-continue, etc.

*How Maurice responded.*
- Type of response and whether it was direct or deferential.

Specific patterns to flag:
- Did a constraint he raised get absorbed as a feature or todo rather than treated as a gate?
- Did an analogy or claim from another participant go without a bridging argument? Did Maurice name this or let it pass?
- Did his vocabulary get flattened (re-emitted in looser terms by another participant without correction)?
- Did he credit before cutting, or did he cut without crediting?
- Did he hold a position under pushback, or walk it back?
- Did he underclaim a win or fail to register a concession made to him?

**4) How Maurice's contributions were received → How received**

For each substantive contribution, note:

*Direct response.*
- What did the other participant(s) do immediately? (Acknowledged, deflected, absorbed, challenged, reframed, ignored, escalated.)
- Did the meeting direction change, did a decision get made, was a commitment extracted, or did the conversation continue unchanged?

*Whether the point moved the conversation.*

*Deferred items.*
- List any contributions Maurice made that were not resolved in the meeting — parked, deflected, or acknowledged but not actioned.

**5) Unresolved items and surface discipline → Unresolved items & discipline**

List:
- Contributions Maurice raised but did not close (consider whether this was appropriate or an avoidance pattern)
- Items he explicitly or implicitly held back from the meeting (off-record, deferred to bilateral)
- Anything that was ratified by another participant in scope that Maurice would likely contest on closer reading

**6) Mentoring advisor summary → Mentoring advisor summary**

Write a short paragraph (5–8 sentences) addressed to the mentoring advisor. The paragraph should:
- State what Maurice accomplished in the meeting
- Name one or two patterns that held or improved relative to known tendencies (accommodation, underclaiming, iteration-as-avoidance, constraint-absorbed-as-feature)
- Name one pattern where he could have been sharper or where something was left on the table
- Note any structural dynamics (other participants' moves, relational framing) the advisor should factor in

Do not write this as an evaluation or performance review. Write it as a concise briefing from someone who watched the meeting closely.

### Style and evidence rules

- Use short declarative sentences throughout.
- Where a transcript passage is directly relevant, quote it briefly (under 20 words) rather than paraphrasing.
- If a move cannot be classified with confidence from the transcript, say so; do not infer intent.
- Sections 2–4 can be combined per exchange if the meeting was short or sparse; do not pad.

## Examples

### Example 1: Conflict Avoidance Analysis (Inspired by Dan Shipper)

**User**: "I download all of my meeting recordings and put them in a folder. Tell me all the times I've subtly avoided conflict."

**Output**:

```markdown
# Conflict Avoidance Patterns

Found 23 instances across 15 meetings where you used indirect
communication or avoided addressing tensions directly.

## Pattern: Hedging on Critical Feedback

**Frequency**: 8 times across 7 meetings

**Example 1: 1:1 with Sarah** - 00:14:32

**What Happened**:
> "So, I was thinking... maybe we could, like, potentially
> consider looking at the timeline again? I mean, if you
> think that makes sense. But whatever you think is best!"

**Why This Matters**:
You needed to address that Sarah's project was behind schedule,
but the hedging language ("maybe", "potentially", "if you think")
and the deflection at the end ("whatever you think") made it easy
for her to miss the urgency.

**Better Approach**:
"Sarah, the project is two weeks behind schedule. We need to
discuss what's blocking progress and create a new timeline
today."

[Additional examples...]

## Recommendations

1. **Name the issue directly** in the first sentence
2. **Remove hedging words** like "maybe," "kind of," "sort of"
3. **Ask specific questions** instead of hinting
4. **Schedule difficult conversations** instead of raising them casually
```

### Example 2: Leadership Facilitation

**User**: "Analyze my team meetings and tell me about my facilitation style."

**Output**: Provides insights on:
- How much you speak vs. team members (60% vs. 40%)
- Whether you ask questions or make statements (3:1 ratio)
- How you handle disagreements (tendency to resolve too quickly)
- Who speaks least and whether you draw them in
- Examples of good and missed facilitation moments

### Example 3: Personal Development Tracking

**User**: "Compare my meetings from Q1 vs. Q2 to see if I've improved my listening skills."

**Output**: Creates a comparative analysis showing:
- Decrease in interruptions (8 per meeting → 3 per meeting)
- Increase in clarifying questions (2 → 7 per meeting)
- Improvement in building on others' ideas
- Specific examples showing the difference
- Remaining areas for growth

### Example 4: Maurice Contribution Mode

**Trigger**: Mentioned on a Notion meeting note page, or asked "write my contribution summary for yesterday's leadership sync."

**Output**: A new "Maurice Contribution Summaries" database entry (not a chat reply), following the six-section structure — Participants & roles, Substantive contribution (with move type: e.g. Constraint gate, Reframe), Communication relative to others (e.g. "a scope constraint he raised was absorbed as a todo rather than a gate — he did not name this"), How received, Unresolved items & discipline, and a 5–8 sentence Mentoring advisor summary. Contrast with Example 1–3: this is not a pattern count across many meetings, it's a single-meeting record of one person's moves and how they landed.

## Setup Tips

### Getting Meeting Transcripts

**From Granola** (free with Lenny's newsletter subscription):
- Granola auto-transcribes your meetings
- Export transcripts to a folder: [Instructions on how]
- Point Claude Code to that folder

**From Zoom**:
- Enable cloud recording with transcription
- Download VTT or SRT files after meetings
- Store in a dedicated folder

**From Google Meet**:
- Use Google Docs auto-transcription
- Save transcript docs to a folder
- Download as .txt files or give Claude Code access

**From Fireflies.ai, Otter.ai, etc.**:
- Export transcripts in bulk
- Store in a local folder
- Run analysis on the folder

### Best Practices

1. **Consistent naming**: Use `YYYY-MM-DD - Meeting Name.txt` format
2. **Regular analysis**: Review monthly or quarterly for trends
3. **Specific queries**: Ask about one behavior at a time for depth
4. **Privacy**: Keep sensitive meeting data local
5. **Action-oriented**: Focus on one improvement area at a time

## Common Analysis Requests

- "When do I avoid difficult conversations?"
- "How often do I interrupt others?"
- "What's my speaking vs. listening ratio?"
- "Do I ask good questions?"
- "How do I handle disagreement?"
- "Am I inclusive of all voices?"
- "Do I use too many filler words?"
- "How clear are my action items?"
- "Do I stay on agenda or get sidetracked?"
- "How has my communication changed over time?"

## Related Use Cases

- Creating a personal development plan from insights
- Preparing performance review materials with examples
- Coaching direct reports on their communication
- Analyzing customer calls for sales or support patterns
- Studying negotiation tactics and outcomes
