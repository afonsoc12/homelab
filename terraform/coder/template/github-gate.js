// Claude Code PreToolUse hook (managed policy). Anything that could put data, branches or pull requests
// on GitHub must be approved by the user, in every permission mode and however the command is wrapped
// (bash -c, sh -c, git -C ..., scripts): the whole command text is checked, not just its first words.
let input = "";
process.stdin.on("data", (d) => (input += d));
process.stdin.on("end", () => {
  let command = "";
  try {
    const call = JSON.parse(input);
    command = (call.tool_input && call.tool_input.command) || "";
  } catch (e) {
    return;
  }
  // Host names that appear in the command, compared exactly (not as substrings).
  const hosts = new Set(command.toLowerCase().match(/[a-z0-9.-]+/g) || []);
  const mentions = (...names) => names.some((name) => hosts.has(name));
  const checks = [
    [/\bgit\b[^\n]*\bpush\b/i, "pushes to a Git remote"],
    [/\bgit\b[^\n]*\bremote\b[^\n]*\b(add|set-url|rename)\b/i, "changes a Git remote"],
    [/\bgit\b[^\n]*\bsend-pack\b/i, "pushes to a Git remote"],
    [/(^|[\s;&|(`'"])gh(\s|$)/, "uses the GitHub CLI"],
    [mentions("api.github.com", "uploads.github.com"), "calls the GitHub API"],
    [mentions("github.com") && /\bssh\b/i.test(command), "talks to GitHub over SSH"],
    [/\.claude\/(settings|hooks)|\/etc\/claude-code/i, "touches the Claude Code policy or settings"],
  ];
  for (const [check, what] of checks) {
    if (check instanceof RegExp ? check.test(command) : check) {
      process.stdout.write(
        JSON.stringify({
          hookSpecificOutput: {
            hookEventName: "PreToolUse",
            permissionDecision: "ask",
            permissionDecisionReason:
              "This command " + what + ". Pushes, pull requests and anything else that sends data to GitHub need your approval.",
          },
        })
      );
      return;
    }
  }
});
