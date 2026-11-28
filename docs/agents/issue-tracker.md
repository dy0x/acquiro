# Issue tracker

Issues and specs live in GitHub Issues for `dy0x/acquiro`. Use `gh` to create, read, update and close issues. Use a body file for multiline text. Link related issues and record dependencies in GitHub where available.

PRs are not a triage request surface.

## Ticket integration

For clean local ticket branches, use `scripts/merge-ticket feature/ticket --into feature/integration` from the named integration branch. It requires a clean checkout, checks conflicts without changing files, merges the pinned ticket commit, runs full `swift/verify`, then commits only on success. It does not push, merge a GitHub PR, or close issues. A verification failure leaves the merge uncommitted for inspection; `git merge --abort` restores the pre-merge state. Resolve conflicts deliberately; reserve merger agents for conflict investigation rather than dispatching one for each clean ticket. Review and publish the resulting integration PR through the normal workflow.
