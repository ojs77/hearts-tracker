# Status

The plan and design are in the owner's local `plans` folder (`2026-12-22-hearts-tracker.md`). They are not public.

## Task 1.1: repository, Swift container, Linux test job, privacy check

- Complete on branch `task/1.1-repo-and-checks` (pull request 1, not merged).
- CI passed on push. A planted fake key on a temporary branch made CI fail; the branch is deleted.
- Open: add the other players' names to the `BLOCKED_NAMES` secret.
- Next: task 1.2.

## Task 1.5: sign-in Worker (server part)

- Test API in `api/` on branch `task/1.5-signin-worker`, stacked on task 1.1.
- 13 behaviour tests and the type check pass in a `node:24` container.
- Not deployed. No Cloudflare or Google resources exist yet. See "Deploy the test API" in `README.md`.
- Open: the iPhone side of sign-in, and proof that it works after Sideloadly signs the app.
