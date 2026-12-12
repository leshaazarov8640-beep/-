% ============================================================
%  Вариант 24. Интеллектуальная система налогового консультирования
%  Дисциплина: «Языки инженерии знаний»
%  Среда: SWI-Prolog 9.x
%
%  Назначение: подбор налогового режима, расчёт налоговой
%  нагрузки и формирование обязательств по отчётности.
% ============================================================

:- encoding(utf8).

% -------- Динамические факты о налогоплательщиках --------
:- dynamic taxpayer/2.
:- dynamic activity/2.
:- dynamic income/2.
:- dynamic expenses/2.
:- dynamic employees/2.
:- dynamic region/2.

% -------- Результаты вывода (рабочая память) --------
:- dynamic eligible_regime/2.
:- dynamic selected_regime/2.
:- dynamic recommended/2.

% ============================================================
%  Справочник налоговых режимов
%  regime(Код, Название, Ставка, ЛимитДохода, МаксРаботников)
% ============================================================
regime(osno, 'ОСНО (общая система)', 20, none, none).
regime(usn_income, 'УСН «доходы»', 6, 60000000, 130).
regime(usn_income_expense, 'УСН «доходы минус расходы»', 15, 60000000, 130).
regime(eshn, 'ЕСХН', 6, 60000000, 300).
regime(npd, 'НПД (самозанятость)', 4, 2400000, 0).
regime(patent, 'Патент (ПСН)', 6, none, 15).

% -------- Допустимость видов деятельности на режимах --------
allowed_activity(usn_income, retail).
allowed_activity(usn_income, services).
allowed_activity(usn_income, production).
allowed_activity(usn_income, agriculture).
allowed_activity(usn_income_expense, retail).
allowed_activity(usn_income_expense, services).
allowed_activity(usn_income_expense, production).
allowed_activity(usn_income_expense, agriculture).
allowed_activity(eshn, agriculture).
allowed_activity(npd, services).
allowed_activity(npd, retail).
allowed_activity(patent, retail).

% ============================================================
%  Вспомогательные предикаты
% ============================================================
share(X, I, S) :- I > 0, S is X / I.

limit_ok(R, I, E) :-
    regime(R, _, _, MaxI, MaxE),
    ( MaxI == none -> true ; I =< MaxI ),
    ( MaxE == none -> true ; E =< MaxE ).

% ============================================================
%  Обратный цепной вывод: кандидаты на режим
%  (порядок правил задаёт приоритет рекомендации)
% ============================================================
candidate(T, npd) :-
    taxpayer(T, individual),
    employees(T, 0),
    activity(T, A), allowed_activity(npd, A),
    income(T, I), I =< 2400000.

candidate(T, eshn) :-
    activity(T, agriculture),
    income(T, I), I =< 60000000.

candidate(T, usn_income_expense) :-
    activity(T, A), allowed_activity(usn_income_expense, A),
    income(T, I), employees(T, E), limit_ok(usn_income_expense, I, E),
    expenses(T, X), share(X, I, S), S > 0.6.

candidate(T, usn_income) :-
    activity(T, A), allowed_activity(usn_income, A),
    income(T, I), employees(T, E), limit_ok(usn_income, I, E).

candidate(_T, osno).

% Первая подходящая рекомендация по приоритету
recommend_regime(T, R) :- candidate(T, R), !.

% ============================================================
%  Модуль расчёта налоговой нагрузки
% ============================================================
tax_amount(T, usn_income, A) :-
    income(T, I), A is round(I * 0.06).

tax_amount(T, usn_income_expense, A) :-
    income(T, I), expenses(T, X),
    P is I - X,
    MinTax is round(I * 0.01),
    Calc is round(P * 0.15),
    A is max(Calc, MinTax).

tax_amount(T, npd, A) :-
    income(T, I), A is round(I * 0.04).

tax_amount(T, eshn, A) :-
    income(T, I), expenses(T, X),
    A is round(max((I - X) * 0.06, I * 0.01)).

tax_amount(T, osno, A) :-
    income(T, I), expenses(T, X),
    VAT is round(I * 0.2 / 1.2),
    Profit is I - X,
    PTax is round(max(0, Profit) * 0.2),
    A is VAT + PTax.

tax_amount(T, patent, A) :-
    income(T, I), A is round(I * 0.06).

% ============================================================
%  Обязательства по отчётности
% ============================================================
obligations(osno, ['НДС — ежеквартально',
                   'Налог на прибыль / НДФЛ — по итогам года',
                   'Декларации — до 25 числа следующего месяца']).
obligations(usn_income, ['Декларация УСН — до 25 апреля',
                         'Авансовые платежи — ежеквартально']).
obligations(usn_income_expense, ['Декларация УСН — до 25 апреля',
                                 'Авансовые платежи — ежеквартально',
                                 'Книга учёта доходов и расходов']).
obligations(eshn, ['Декларация ЕСХН — до 25 марта',
                   'Авансовый платёж — до 25 июля']).
obligations(npd, ['Налог уплачивается ежемесячно до 28 числа',
                  'Декларация не требуется']).
obligations(patent, ['Оплата патента — в сроки, установленные НК РФ',
                     'Декларация не требуется']).

% ============================================================
%  Механизм объяснений
% ============================================================
expense_note(T, Text) :-
    ( expenses(T, X), income(T, I) ->
        share(X, I, S),
        Pct is round(S * 100),
        format(atom(Text), ' Доля подтверждённых расходов: ~w %.', [Pct])
    ;   Text = ''
    ).

explain(T, R, Text) :-
    regime(R, Name, Rate, _, _),
    taxpayer(T, TP),
    activity(T, A),
    income(T, I),
    employees(T, E),
    expense_note(T, ExText),
    format(atom(Text),
        'Выбран режим: ~w (ставка ~w%). Налогоплательщик ~w (тип: ~w), деятельность: ~w, годовой доход: ~w руб., работников: ~w.~w',
        [Name, Rate, T, TP, A, I, E, ExText]).

% ============================================================
%  Прямой цепной вывод (прямая цепочка рассуждений)
%  1) из фактов выводятся допустимые режимы (eligible_regime/2);
%  2) из них выбирается режим с минимальной налоговой нагрузкой
%     (selected_regime/2), процесс повторяется до неподвижной точки.
% ============================================================
run_forward_chaining :-
    retractall(eligible_regime(_, _)),
    retractall(selected_regime(_, _)),
    forall((taxpayer(T, _), candidate(T, R)),
           assertz(eligible_regime(T, R))),
    findall(T, taxpayer(T, _), Ts),
    forall(member(T, Ts),
           ( findall(A - R, (eligible_regime(T, R), tax_amount(T, R, A)), Pairs),
             sort(1, @=<, Pairs, [_-Best|_]),
             assertz(selected_regime(T, Best)) )).

% ============================================================
%  Работа с базой фактов
% ============================================================
reset_kb :-
    retractall(taxpayer(_, _)),
    retractall(activity(_, _)),
    retractall(income(_, _)),
    retractall(expenses(_, _)),
    retractall(employees(_, _)),
    retractall(region(_, _)),
    retractall(eligible_regime(_, _)),
    retractall(selected_regime(_, _)),
    retractall(recommended(_, _)).

assert_client(Name, Type, Activity, Income, Expenses, Employees, Region) :-
    assertz(taxpayer(Name, Type)),
    assertz(activity(Name, Activity)),
    assertz(income(Name, Income)),
    assertz(expenses(Name, Expenses)),
    assertz(employees(Name, Employees)),
    assertz(region(Name, Region)).

% ============================================================
%  Отчёт по одному налогоплательщику
% ============================================================
report_client(T, R) :-
    write('--------------------------------------------------'), nl,
    ( taxpayer(T, TP) -> true ; TP = unknown ),
    format('Налогоплательщик: ~w (тип: ~w)~n', [T, TP]),
    regime(R, Name, Rate, _, _),
    format('Рекомендованный режим: ~w (ставка ~w%)~n', [Name, Rate]),
    ( tax_amount(T, R, Amt) ->
        format('Налог за год: ~w руб.~n', [Amt])
    ;   true ),
    obligations(R, Obl),
    format('Отчётность:~n', []),
    forall(member(O, Obl), format('   - ~w~n', [O])),
    explain(T, R, Text),
    format('Обоснование: ~w~n', [Text]).

% Показать все допустимые режимы и суммы налога
show_all_regimes(T) :-
    format('~nВсе допустимые режимы для ~w (по возрастанию налога):~n', [T]),
    findall(R - A, (candidate(T, R), tax_amount(T, R, A)), Pairs),
    sort(2, @=<, Pairs, Sorted),
    forall(member(R - A, Sorted),
           ( regime(R, Name, _, _, _),
             format('   ~w — ~w руб.~n', [Name, A]) )).

% ============================================================
%  Демонстрационный сценарий
% ============================================================
demo :-
    reset_kb,
    assert_client(client1, individual_entrepreneur, retail,
                  8000000, 3000000, 4, moscow),
    assert_client(client2, individual, services,
                  1500000, 300000, 0, spb),
    assert_client(client3, company, production,
                  100000000, 60000000, 50, moscow),
    assert_client(client4, individual_entrepreneur, agriculture,
                  20000000, 12000000, 10, krasnodar),
    run_forward_chaining,
    write('=================================================='), nl,
    write('  СИСТЕМА НАЛОГОВОГО КОНСУЛЬТИРОВАНИЯ (вариант 24)'), nl,
    write('=================================================='), nl,
    forall(selected_regime(T, R), report_client(T, R)),
    ( selected_regime(client1, _) -> show_all_regimes(client1) ; true ),
    nl,
    write('Демонстрация завершена.'), nl.

:- initialization(demo, main).
