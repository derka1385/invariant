% Trusted facts for the demo workspace, in the format of Bhavik's engine
% (invariant-policy/policy/policy_engine.pl). INVENTED DATA, no real team member.
% Same people, scopes and protected files as demo.pl.
%
% The mk_Demo… values are synthetic fixtures. For a live host, replace them with keys
% assigned by that host to each authorized member. Match keys exactly, including case.
% The workspace id is "<org_id>.<workspace_id>" as the host sends them: a request naming another
% organisation names an unknown workspace and is denied.
% In production this file lives in host-controlled storage, outside the synchronized folder.

policy_revision(1).

org('demo-org').
workspace('demo-org.demo-repo', 'demo-org', "/srv/synchack/demo-repo", case_insensitive).

member(mk_DemoAdmin0000000, 'demo-org').
member(mk_DemoAlice0000000, 'demo-org').
member(mk_DemoBob000000000,   'demo-org').
member(mk_DemoCarol0000000, 'demo-org').

agent_state(mk_DemoAdmin0000000, active).
agent_state(mk_DemoAlice0000000, active).
agent_state(mk_DemoBob000000000,   active).
agent_state(mk_DemoCarol0000000, revoked).

workspace_member(mk_DemoAdmin0000000, 'demo-org.demo-repo', editor).
workspace_member(mk_DemoAlice0000000, 'demo-org.demo-repo', editor).
workspace_member(mk_DemoBob000000000,   'demo-org.demo-repo', editor).
workspace_member(mk_DemoCarol0000000, 'demo-org.demo-repo', editor).

role_permits(editor, read).
role_permits(editor, write).
role_permits(editor, create).
role_permits(editor, delete).
role_permits(editor, rename).

scope(mk_DemoAdmin0000000, 'demo-org.demo-repo', []).
scope(mk_DemoAlice0000000, 'demo-org.demo-repo', ["frontend"]).
scope(mk_DemoBob000000000,   'demo-org.demo-repo', ["backend"]).
scope(mk_DemoCarol0000000, 'demo-org.demo-repo', ["docs", "public"]).

protected('demo-org.demo-repo', ["package.json"],           review).
protected('demo-org.demo-repo', ["frontend", "package.json"], review).
protected('demo-org.demo-repo', ["backend", "package.json"],  review).
protected('demo-org.demo-repo', ["makefile"],               review).
protected('demo-org.demo-repo', [".synchackignore"],        review).
protected('demo-org.demo-repo', [".claude"],                review).
protected('demo-org.demo-repo', [".github"],                review).
protected('demo-org.demo-repo', ["protected"],              review).

control_dir('demo-org.demo-repo', [".synchack"]).
control_dir('demo-org.demo-repo', [".invariant"]).
control_dir('demo-org.demo-repo', [".git"]).

secret_name(".env").
secret_name("id_rsa").
secret_name("id_ed25519").
secret_name("credentials.json").
secret_suffix(".pem").
secret_suffix(".key").
secret_suffix(".pfx").
