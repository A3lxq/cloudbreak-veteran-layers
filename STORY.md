# Ticket 7: Layers

Ticket 7 isn't a live system — it's a CI build-artifact server, kept
around because nobody ever scheduled it for cleanup, holding a
downloaded tarball of numbered build layers from a release that
shipped over a year ago.

Dana's ticket here reads like forensics, not pentesting: a secret
got added in an early layer, then "deleted" in a later one. Deleting
a file in a later Docker layer never actually scrubs the earlier
layer's own copy — it just hides it from the final image. The
secret's still sitting in the tarball, exactly where it always was.

"Nobody built this to be attacked," Dana wrote. "It just never
occurred to anyone that old layers are old evidence." It's also the
last ticket she filed before the archive. Ticket 8 is the one she
numbered last — the one that would have closed the Null Postmortem
for good, if anyone had read it.
