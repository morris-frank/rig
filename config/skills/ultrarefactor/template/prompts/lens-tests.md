# Lens: tests, guards and scaffolding

Look at test code and the guard apparatus around it: lint scripts, boundary
or architecture checks and their fixtures, schemas with generated code, and
golden files.

Judge what each protects and what it costs:

- tests that assert implementation details, duplicate library guarantees,
  test mocks rather than behaviour, or are mostly setup;
- tests of code that other lenses would delete (name the code);
- several tests protecting the same invariant;
- lint rules and boundary checks that guard boundaries which no longer
  exist, or that a smaller rule could cover;
- generated code and schemas for contracts with one producer and one
  consumer inside this repo, where a plain Go type would do;
- golden files nobody can review.

Keep anything that protects a domain invariant, access control, persisted
formats, data safety or a past regression: say which those are. Estimate
lines freed per item.
