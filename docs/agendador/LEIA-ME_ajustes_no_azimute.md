# Ajustes no Azimute: respeitar o prazo exato dos botões

Pedido: o cartão deve voltar exatamente no prazo mostrado em Errei, Difícil, Bom e Fácil.
Base conferida: v3.38.7 (commit f8a895d). Nada em `index.html` foi alterado neste ramo.

## Situação atual

O Azimute já tem o motor do Anki (`sm2Schedule`, em `index.html`). Não é preciso reescrevê-lo.
O prazo não muda entre mostrar o botão e clicar. Os desvios são estes:

| Desvio | Onde | Exemplo testado |
|---|---|---|
| Cartão em aprendizado aparece até 20 min antes quando a fila acaba | `ANK.ahead`, em `fcOrder()` e no cartão do Hoje | cartão de 1 min reaparece após 1 s |
| Variação aleatória dos dias | `ankiIvl()` | Fácil de cartão novo configurado em 4 d sai 3, 4 ou 5 d; revisão de 10 d com Bom sai de 22 a 28 d em vez de 25 d |
| Botão mostra prazo arredondado | `formatDue()` | 51 dias aparece como "1,7mês"; 5 min 30 s aparece como "6m" |
| Passos só aceitam minutos | `fcSteps`, em `CHG` | não dá para digitar `2h` ou `1d` |

## Ajustes propostos

Criar em ⚙ Opções do agendador a caixa **"Prazo exato"** (`CFG().fcExato`). Desligada, tudo fica como hoje.

1. **Sem variação:** em `FCP()`, incluir `fuzz: !c.fcExato`. O motor já aceita `fuzz: false`.
2. **Sem adiantar:** trocar `ANK.ahead` por `(CFG().fcExato ? 0 : ANK.ahead)` em `fcOrder()` e no Hoje. A tela de espera que abre o cartão na hora já existe.
3. **Rótulo exato:** com a opção ligada, `formatDue()` mostra minutos e segundos sem arredondar e dias em dias ("51 d", não "1,7mês").
4. **Unidades nos passos:** aceitar `10`, `10min`, `2h`, `1d`, `2sem` e guardar em minutos. Número sem unidade continua sendo minuto, para não quebrar as opções já salvas.

## Manter como está

- **Virada do dia às 4h.** Prazos em dias liberam o cartão no dia certo, a partir das 4h, e não na mesma hora do clique. É o comportamento do Anki. A especificação geral propõe hora exata; no Azimute, só mudar se o Christian pedir.
- Progresso já gravado. Os ajustes valem para as próximas respostas.

## Conferência

Com "Prazo exato" ligado e o agendador Anki padrão:

| Situação | Errei | Difícil | Bom | Fácil |
|---|---|---|---|---|
| Cartão novo | 1 min | 5 min 30 s | 10 min | 4 d |
| Revisão de 10 d, facilidade 2,5, sem atraso | 10 min | 12 d | 25 d | 33 d |

Um cartão marcado com Errei não pode aparecer antes de 1 min, mesmo com a fila vazia.

## Arquivos desta pasta

- `especificacao_agendador_anki.md`: regras e fórmulas gerais.
- `agendador_anki.gd`: versão em Godot, só como referência. O Azimute é em JavaScript e não usa este arquivo.
