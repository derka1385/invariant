/*  INVARIANT LLM gateway policy.

    Same pattern as invariant-policy/policy/policy_engine.pl (Bhavik's engine):
      * the host loads a trusted facts file, read as data (no clauses, no directives),
      * the gateway sends ONE JSON request per line on stdin, gets ONE JSON answer per line,
      * anything unknown, malformed or missing is denied.

    Command line:  swipl -q -g gateway_policy:main -t halt gateway_policy.pl -- --facts FILE

    Facts (see policy/demo.pl):
      policy_revision("...").                 exactly one
      requester(Id, Role, active|revoked).
      provider(Name).                         approved upstream providers
      model(Provider, Model).                 approved models per provider
      may_use(Role, Provider).
      category_action(Role, Category, allow|redact|review|deny).   request direction
      response_action(Category, allow|redact|deny).                response direction
      reviewer(Role).                         roles that may approve a REVIEW
      detector_mode(off|advisory|required).   at most one; default advisory
    A category with no rule is denied. Redaction happens only where a rule says redact.
*/
:- module(gateway_policy, [main/0, decide/2, load_policy/1]).
:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(pairs)).
:- use_module(library(http/json)).

:- dynamic t/1, loaded/0.

categories([api_key, private_key, credential, email, phone, payment_card, iban,
            national_id, confidential, uninspectable]).

fact_shape(policy_revision(R)) :- string(R).
fact_shape(requester(I, R, S)) :- atom(I), atom(R), memberchk(S, [active, revoked]).
fact_shape(provider(P)) :- atom(P).
fact_shape(model(P, M)) :- atom(P), atom(M).
fact_shape(may_use(R, P)) :- atom(R), atom(P).
fact_shape(category_action(R, C, A)) :- atom(R), categories(Cs), memberchk(C, Cs), memberchk(A, [allow, redact, review, deny]).
fact_shape(response_action(C, A)) :- categories(Cs), memberchk(C, Cs), memberchk(A, [allow, redact, deny]).
fact_shape(reviewer(R)) :- atom(R).
fact_shape(detector_mode(M)) :- memberchk(M, [off, advisory, required]).

load_policy(File) :-
    setup_call_cleanup(open(File, read, In, [encoding(utf8)]), read_facts(In, Facts), close(In)),
    findall(R, member(policy_revision(R), Facts), Rs),
    (   Rs = [_] -> true ; throw(error(policy_error(need_exactly_one_policy_revision), _)) ),
    findall(M, member(detector_mode(M), Facts), Ms),
    (   length(Ms, N), N =< 1 -> true ; throw(error(policy_error(several_detector_modes), _)) ),
    transaction(( retractall(t(_)), retractall(loaded),
                  forall(member(F, Facts), assertz(t(F))), assertz(loaded) )).

read_facts(In, Facts) :-
    read_term(In, T, [syntax_errors(error), double_quotes(string)]),
    (   T == end_of_file -> Facts = []
    ;   ground(T), \+ T = (_ :- _), \+ T = (:- _), fact_shape(T)
    ->  Facts = [T|Rest], read_facts(In, Rest)
    ;   throw(error(policy_error(rejected_fact(T)), _))
    ).

revision(R) :- t(policy_revision(R)), !.
revision("none").

detector_mode(M) :- t(detector_mode(M)), !.
detector_mode(advisory).

%!  decide(+Request, -Decision)
%   Request: req(Requester, Provider, Model, Categories, Direction, Detector)
%         or approve(Requester).
%   Decision: allow | redact(Cats) | review(Reasons) | deny(Reasons)

decide(_, deny(["no_policy_loaded"])) :- \+ loaded, !.
decide(approve(Who), D) :- !,
    (   t(requester(Who, Role, active)), t(reviewer(Role)) -> D = allow
    ;   D = deny(["not_a_reviewer"])
    ).
decide(req(Who, P, M, Cats, Dir, Det), D) :-
    (   \+ t(requester(Who, _, _))              -> D = deny(["unknown_requester"])
    ;   t(requester(Who, _, revoked))           -> D = deny(["requester_revoked"])
    ;   \+ t(provider(P))                       -> D = deny(["provider_not_approved"])
    ;   t(requester(Who, Role, active)), \+ t(may_use(Role, P))
                                                -> D = deny(["provider_not_allowed_for_role"])
    ;   \+ t(model(P, M))                       -> D = deny(["model_not_approved"])
    ;   t(requester(Who, Role, active)),
        maplist(category_rule(Dir, Role), Cats, Actions),
        pairs_keys_values(Pairs, Cats, Actions),
        combine(Pairs, D0),
        with_detector(Dir, Det, D0, D)
    ).

category_rule(request, Role, C, A)  :- ( t(category_action(Role, C, A0)) -> A = A0 ; A = deny ).
category_rule(response, _, C, A)    :- ( t(response_action(C, A0)) -> A = A0 ; A = deny ).

combine(Pairs, D) :-
    findall(R, (member(C-deny, Pairs), tagged("category_denied", C, R)), Denied),
    findall(R, (member(C-review, Pairs), tagged("category_review", C, R)), Review),
    findall(S, (member(C-redact, Pairs), atom_string(C, S)), Redact0),
    sort(Redact0, Redact),
    (   Denied \== [] -> D = deny(Denied)
    ;   Review \== [] -> D = review(Review)
    ;   Redact \== [] -> D = redact(Redact)
    ;   D = allow
    ).

tagged(Tag, C, R) :- format(string(R), "~w:~w", [Tag, C]).

%   The detector can only make a decision stricter, never looser.
with_detector(_, _, deny(R), deny(R)) :- !.
with_detector(response, _, D, D) :- !.
with_detector(request, Det, D0, D) :-
    detector_mode(Mode),
    (   Mode == off                              -> D = D0
    ;   Det == risky                             -> add_review("detector_risky", D0, D)
    ;   Mode == required, Det \== safe           -> D = deny(["detector_unavailable"])
    ;   D = D0
    ).

add_review(R, review(Rs), review([R|Rs])) :- !.
add_review(R, _, review([R])).

/* ---------------- JSON lines ---------------- */

ident(S, A) :-
    string(S), string_length(S, L), L > 0, L =< 120,
    string_codes(S, Cs), forall(member(C, Cs), id_code(C)),
    atom_string(A, S).

id_code(C) :- code_type(C, alnum), C < 128, !.
id_code(C) :- memberchk(C, `_-.:@`).

json_request(J, approve(Who)) :-
    get_dict(op, J, "approve"), !,
    ident(J.requester, Who).
json_request(J, req(Who, P, M, Cats, Dir, Det)) :-
    get_dict(op, J, "decide"),
    ident(J.requester, Who), ident(J.provider, P), ident(J.model, M),
    is_list(J.categories),
    categories(Known),
    maplist([S, C]>>(string(S), atom_string(C, S), memberchk(C, Known)), J.categories, Cats0),
    sort(Cats0, Cats),
    atom_string(Dir, J.direction), memberchk(Dir, [request, response]),
    atom_string(Det, J.detector), memberchk(Det, [safe, risky, unknown, unavailable, off]).

answer(D, _{decision: Name, reasons: Reasons, redact: Redact, policy_revision: Rev}) :-
    revision(Rev),
    (   D == allow        -> Name = allow,  Reasons = [], Redact = []
    ;   D = redact(Cs)    -> Name = redact, Reasons = [], Redact = Cs
    ;   D = review(Rs)    -> Name = review, Reasons = Rs, Redact = []
    ;   D = deny(Rs)      -> Name = deny,   Reasons = Rs, Redact = []
    ).

serve_loop :-
    read_line_to_string(user_input, Line),
    (   Line == end_of_file -> true
    ;   (   catch(( atom_json_dict(Line, J, [value_string_as(string), tag('')]),
                    json_request(J, Req), decide(Req, D) ), _, fail)
        ->  true
        ;   D = deny(["malformed_request"])
        ),
        answer(D, Resp),
        json_write_dict(user_output, Resp, [width(0)]), nl(user_output), flush_output(user_output),
        serve_loop
    ).

main :-
    set_stream(user_input, encoding(utf8)), set_stream(user_output, encoding(utf8)),
    current_prolog_flag(argv, Argv),
    (   append(_, ['--facts', File|_], Argv)
    ->  catch(load_policy(File), E,
              ( print_message(error, E),
                format(user_error, "gateway_policy: facts not loaded, denying everything~n", []) ))
    ;   format(user_error, "gateway_policy: no --facts given, denying everything~n", [])
    ),
    serve_loop.
