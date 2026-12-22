# Use the ForeverCore that Shortest Path brings

Other Forever addons embed their own copy of ForeverCore. Uncharted cannot do anything without Shortest Path Forever, which already carries one, so we use that copy and need no packaging step. Both are listed under `OptionalDeps` rather than `Dependencies`, because the client silently skips an addon whose dependency is missing, and we want to tell the player what to install or update.
