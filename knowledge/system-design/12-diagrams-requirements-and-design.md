# Diagrams: use cases, user flows, sequence diagrams, ERDs and C4 in Mermaid

Who draws what: the business analyst draws the "what" (actors, use cases, user
flows); the designer draws the "how" (C4 container view, sequence diagrams, ERD).

## Use cases (business analyst)
- Actors sit outside the system: people, roles or other systems with a goal.
- A use case is a goal an actor achieves, named verb + noun ("Issue student card"),
  built from the steps the actor or the system carries out. Not a screen, not a button.
- Every use case has an ID (UC-nn) and lists the FR IDs it covers; every FR has a use case.
- Draw it as a Mermaid `flowchart LR`: actor on the left, use cases inside a subgraph
  that stands for the system boundary.

## Sequence diagrams (designer)
- Derive them from the use cases: one per critical use case, sign-in at least.
- Participants are the real components from the C4 view, with the same names.
- Show the authentication and authorization checks as messages, and say for each call
  whether it is synchronous (`->>`) or a queued/async step; replies use `-->>`.
- Use `alt` for the error path that matters (refused, not found, conflict).

## ERD (designer)
- Every entity has a primary key; name entities in the singular, consistently.
- Cardinality has a minimum and a maximum on each end (crow's foot):
  one-to-one, one-to-many, many-to-many. The foreign key goes on the "many" side.
- A many-to-many relationship becomes a junction entity (Student and Course meet in
  Enrollment), which is also where the relationship's own data lives.
- Mark personal and sensitive fields (POPIA) so the audit can trace them.
- The ERD and the API spec agree: every field an endpoint reads or writes exists here.

## C4 and architecture diagrams (designer)
- Know the reader: a context view for stakeholders, a container view for engineers.
- One name per thing everywhere: "Card Service" in the diagram is "Card Service" in the text.
- Label each arrow with what flows and whether it is sync or async; show trust boundaries.
- Keep diagrams as code next to the docs, so a rename updates one place, and explain the
  "why" of major decisions in the text, not in the picture.

## Mermaid syntax that renders everywhere
- One fenced block per diagram, tagged `mermaid`; GitHub renders it with no extra tools.
- Node IDs are single alphanumeric words (`cardSvc`), never sentences.
- Put any label with spaces or special characters in double quotes:
  `cardSvc["Card Service (API)"]`.
- No `%%{init}%%` directives, themes or styling: some renderers break on them.
- Edges may only reference nodes that exist; a typo silently creates a new node.
- Avoid IDs starting with `o` or `x` right after an edge (`--o`, `--x` are markers).

## Further reading (learning references; official Mermaid and UML docs win where they differ)
- Mermaid docs: https://mermaid.js.org/intro/
- freeCodeCamp, diagrams as code with Mermaid, GitHub and VS Code:
  https://www.freecodecamp.org/news/diagrams-as-code-with-mermaid-github-and-vs-code/
- freeCodeCamp, Mermaid flowcharts (IDs, quoting, deprecated directives):
  https://www.freecodecamp.org/news/use-mermaid-javascript-library-to-create-flowcharts/
- freeCodeCamp, diagrams in GitHub Markdown:
  https://www.freecodecamp.org/news/how-to-add-diagrams-to-github-readme/
- freeCodeCamp, system architecture documentation best practices:
  https://www.freecodecamp.org/news/system-architecture-documentation-best-practices-and-tools/
- freeCodeCamp, crow's foot notation (cardinality):
  https://www.freecodecamp.org/news/crows-foot-notation-relationship-symbols-and-how-to-read-diagrams/
- freeCodeCamp, designing structured database systems with SQL (keys, junction tables):
  https://www.freecodecamp.org/news/how-to-design-structured-database-systems-using-sql-full-book/
- freeCodeCamp, software system design for beginners (use case, class, sequence UML):
  https://www.freecodecamp.org/news/software-system-design-for-beginners/
