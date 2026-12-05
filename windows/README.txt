INVARIANT Companion for Windows — user-testing preview

1. Double-click INVARIANT.exe. If you have the ZIP version, extract it
   and double-click Start-INVARIANT.cmd instead. Keep its window open
   while syncing. The browser opens the interface on this PC.
2. Connect both computers to the same local network. If Windows Firewall
   asks for access, allow it on private networks. The companion appears in
   the Mac owner's Invite nearby devices list.
3. When the Mac owner sends an invitation, enter the code shown on their
   screen. The companion verifies the host's TLS key and creates a local
   copy under the Windows user's home directory. You can also paste a
   complete invitation if your network blocks device discovery.
4. The project shows local files, members and activity. Open Decisions to
   inspect the host's decision, reason, policy, detector result and latency
   when those values are present. Refresh to see newer decisions.

A normal member sees decisions for their own changes. The host applies the
existing permissions and publication rules. In the Mac's local review mode,
a change is held for the workspace owner's approval. AgentDoG workspaces
also record the verdict of the model running on the host Mac.

Stop with Ctrl+C in the launcher window. Test first with synthetic files.
