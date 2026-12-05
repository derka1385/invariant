INVARIANT Companion for Windows — user-testing preview

1. Extract the entire ZIP into a local folder.
2. Double-click Start-INVARIANT.cmd. Keep its window open while syncing.
   The browser opens the interface on this PC. If Node is not bundled,
   install Node.js 24 or newer from https://nodejs.org/en/download first.
3. On the host Mac, open the workspace in INVARIANT and use Copy invitation.
   Send the complete invitation privately to the tester. The host Mac must
   stay online. Both devices need an existing network route to each other.
4. On Windows choose Paste an invitation and paste the full invitation.
   SyncHack creates a new local copy under the Windows user's home directory.
5. The project shows local files, members and activity. Open Decisions to
   inspect the host's decision, reason, policy, detector result and latency
   when those values are present. Refresh to see newer decisions.

A normal member sees decisions for their own changes. The host applies the
existing permissions and publication rules. In the Mac's local review mode,
a change can be held for the workspace owner's approval. AgentDoG and Prolog
details appear when the host uses those services.

Stop with Ctrl+C in the launcher window. Test first with synthetic files.
