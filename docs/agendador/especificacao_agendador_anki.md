# Especificação: agendador de revisões estilo Anki

Texto para colar na ferramenta ou IA que programa o aplicativo. Vale para qualquer linguagem.

## 1. Regra principal (inegociável)

O prazo exibido no botão é exatamente o prazo gravado.

1. Ao revelar a resposta, calcule os 4 prazos **uma única vez** e guarde o resultado.
2. Mostre em cada botão o prazo calculado (ex.: "Bom: 3 d").
3. No clique, grave `vence_em = horário do clique + prazo guardado`. **Não recalcule.**
4. Não aplique sorteio (fuzz), não arredonde o vencimento e não o mova para o início do dia.
5. Se o prazo não couber em uma unidade inteira, mostre composto ("1 h 30 min"). Nunca "≈ 2 h".
6. A carta só volta à fila quando `agora >= vence_em`.

## 2. Unidades de tempo

| Escrita | Significado | Cálculo |
|---|---|---|
| `10min` ou `10m` | minutos | n × 60 s |
| `2h` | horas | n × 3.600 s |
| `3d` | dias | n × 86.400 s |
| `2sem` | semanas | n × 604.800 s |
| `1mes` ou `1mo` | meses | mesmo dia e hora do mês seguinte |

- `m` é sempre **minuto**. Mês é `mes`.
- Mês sem o dia correspondente: usar o último dia (31/01 + 1 mês = 28 ou 29/02).
- Recusar com mensagem de erro: número sem unidade, zero, negativo, unidade desconhecida e `s` (ambíguo entre segundo e semana).

## 3. Dados de cada carta

| Campo | Conteúdo |
|---|---|
| `estado` | nova, aprendendo, revisao ou reaprendendo |
| `passo` | posição atual na lista de passos (começa em 0) |
| `intervalo_dias` | último intervalo de revisão |
| `ease` | fator de facilidade (inicial 2,5; mínimo 1,3) |
| `vence_em` | data e hora do vencimento, em segundos Unix |
| `repeticoes`, `lapsos` | contadores |

## 4. Modo fixo

Cada botão aplica sempre o tempo digitado pelo usuário, em qualquer estado da carta.
Exemplo: Errei `10min`, Difícil `1d`, Bom `1sem`, Fácil `1mes`.

## 5. Modo Anki

Padrões: passos de aprendizado `1min 10min`; reaprendizado `10min`; graduação `1d`; fácil `4d`; intervalo mínimo `1d`; multiplicador do difícil 1,2; bônus do fácil 1,3; modificador 1,0; novo intervalo após erro 0.

### 5.1 Carta nova ou aprendendo

| Botão | Ação |
|---|---|
| Errei | volta ao primeiro passo |
| Difícil | no primeiro passo, média dos dois primeiros; se houver só um passo, 1,5 × ele (no máximo 1 dia a mais); nos demais, repete o passo atual |
| Bom | avança um passo; no último, vira revisão com o intervalo de graduação |
| Fácil | vira revisão na hora, com o intervalo fácil |

Estas respostas não alteram o `ease`.

### 5.2 Carta em revisão

`I` = intervalo atual em dias; `A` = dias inteiros de atraso; `E` = ease antes da resposta; `M` = modificador.

| Botão | Novo intervalo (dias) | Ease |
|---|---|---|
| Errei | `máx(mínimo, I × novo_intervalo)`, e a carta vai para o reaprendizado | − 0,20 |
| Difícil | `I × 1,2 × M`, no mínimo `I + 1` | − 0,15 |
| Bom | `(I + A/2) × E × M`, no mínimo Difícil + 1 | não muda |
| Fácil | `(I + A) × E × 1,3 × M`, no mínimo Bom + 1 | + 0,15 |

Arredonde para dias inteiros **antes** de mostrar no botão. O ease nunca fica abaixo de 1,3.

### 5.3 Carta reaprendendo

Usa os passos de reaprendizado com as regras do item 5.1, exceto:
- Bom no último passo: volta à revisão com o intervalo reduzido definido no erro.
- Fácil: volta à revisão com esse intervalo + 1 dia.

## 6. Testes de aceitação

| Situação | Errei | Difícil | Bom | Fácil |
|---|---|---|---|---|
| Carta nova | 1 min | 5 min 30 s | 10 min | 4 d |
| Segundo passo | 1 min | 10 min | 1 d | 4 d |
| Revisão: I = 10, E = 2,5, sem atraso | 10 min | 12 d | 25 d | 33 d |
| A mesma, com 4 dias de atraso | 10 min | 12 d | 30 d | 46 d |
| Reaprendendo, após erro | 10 min | 15 min | 1 d | 2 d |

Em todos os casos, confira: `vence_em − horário do clique = prazo mostrado no botão`.

## 7. Diferenças intencionais em relação ao Anki

- O Anki soma uma pequena variação aleatória aos prazos; aqui não há.
- O Anki converte em dias inteiros os passos que atravessam a virada do dia; aqui vale a hora exata.
- Este é o algoritmo clássico (SM-2 modificado). O Anki também oferece o FSRS, que não está incluído.
