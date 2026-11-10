# Local correction learning — v1.4.0

Learning uses explicit rejection, not silent acceptance. After an automatic
replacement is observed in the same focused field, its original token is kept in
memory for at most ten seconds. Cmd+Z is passed through normally. If that undo
restores the original token in the same app, window and field, the token becomes
an exception for subsequent automatic corrections.

Only a per-installation salted SHA-256 digest is persisted, not the token,
replacement, sentence, file name or document contents. The exception set is
bounded to 2,048 entries. Disabling learning prevents new exceptions; existing
exceptions remain respected until Reset learning clears them. No neural model
is retrained, and no network service receives feedback.

Counters distinguish verified insertions and observed undo operations. A verified
insertion means the replacement appeared in the field, not that its language or
meaning was correct. Lack of an undo is never treated as a positive training label.

Save As and Finder file-name fields are excluded from automatic rewriting.
Manual Command language changes invalidate pending automatic replacements;
input-source retries stop after further input or a foreground-app change.
