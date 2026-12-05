# Forever Interrupts — Planejamento

> Addon de WoW Forever que mostra, numa grade no estilo do Decursive, todos os casts dos monstros com quem o jogador está em combate. Cada quadrado traz o ícone do feitiço e o nome do mob. Um clique no quadrado lança no mob um interrupt válido da classe do jogador.
> Gerado em 2026-12-05, no formato da skill `jira-planejamento` (saída em arquivo, sem criar cards no Jira), seguindo o padrão de `forever-endgame-bis/docs/planejamento.md`.

## Convenções

| Item | Valor |
|---|---|
| Repositório | [`Gabryelryba/forever-interrupts`](https://github.com/Gabryelryba/forever-interrupts) (GitHub, **público**, criado em 2026-12-05) |
| Nome do addon | Forever Interrupts (pasta `ForeverInterrupts`), comando `/fint`. Nome provisório, fácil de trocar antes do `H1.1.2` |
| Cliente | WoW Forever, `## Interface: 16001`, Lua 5.1 |
| Pasta de AddOns | `C:\Games\World of Warcraft\_forever_\Interface\AddOns` (junction para o repositório, como no Endgame BiS) |
| Idioma | Cards e comentários em português; interface do addon em inglês (sem localização no MVP) |
| Prefixos de sub-tarefa | `[Repo]` infraestrutura, testes e CI · `[Addon]` código Lua. Um repositório só; o prefixo indica a área |
| IDs dos cards | `H<épico>.<história>.<n>` (ex.: `H2.1.3`), usados em branches, commits e PRs |
| Branch / commit | `feature/<id>-<resumo>`; commits curtos em português, sem coautoria do Claude; um PR por história |
| Testes | `tests/run.lua` com stubs da API do WoW (mesmo esquema do Endgame BiS), Lua 5.1 no WSL e `luac -p` em todos os arquivos |

## Status

Legenda: ⬜ pendente · 🔄 em andamento · 🔍 em PR ou aguardando outra etapa · ✅ concluído (código mesclado na `main`)

Coluna **Jogo**: validação dentro do WoW Forever pelo checklist `docs/validacao.md`. Fica ⏳ até a revisão em jogo; ➖ quando não se aplica.

| ID | Sub-tarefa | Status | PR | Jogo |
|---|---|---|---|---|
| `H1.1.1` – `H1.1.4` | Repositório, esqueleto, testes e link | 🔍 | branch `feature/h1-fundacao` enviada, sem PR | ⏳ |
| `H1.2.1` – `H1.2.2` | Sonda da API de casts (`/fint probe`) | 🔍 | branch `feature/h1-fundacao` | ⏳ rodar a sonda em combate |
| `H2.1.1` – `H2.1.4` | Rastreador de casts por unit token | ⬜ | | ⏳ |
| `H2.2.1` – `H2.2.2` | Reserva pelo combat log | ⬜ | | ⏳ |
| `H3.1.1` – `H3.1.4` | Grade de quadrados estilo Decursive | ⬜ | | ⏳ |
| `H3.2.1` – `H3.2.2` | Tooltip e lista em texto | ⬜ | | ⏳ |
| `H4.1.1` – `H4.1.3` | Tabela de interrupts por classe | ⬜ | | ⏳ |
| `H4.2.1` – `H4.2.3` | Clique seguro que lança o interrupt | ⬜ | | ⏳ |
| `H4.3.1` – `H4.3.2` | Estados: recarga, alcance, imune | ⬜ | | ⏳ |
| `H5.1.1` – `H5.1.2` | Configurações | ⬜ | | ⏳ |
| `H5.2.1` – `H5.2.3` | README, CI e validação em jogo | ⬜ | | ⏳ |

## Decisões tomadas

1. **Decursive só como referência visual e de fluxo.** O layout reproduz a ideia dele: uma grade compacta de quadrados (os "micro unit frames"), uma alça para arrastar, travar e redimensionar, um quadrado aceso quando há algo a fazer e um clique para agir. Código, texturas e skin são escritos do zero; nenhum arquivo do Decursive entra no repositório.
2. **Um quadrado = um mob com unit token.** Lançar feitiço por clique é uma ação protegida: só um botão seguro (`SecureActionButtonTemplate`) clicado pelo jogador pode fazer isso. E, em combate, um addon **não pode** mudar atributos, posição, tamanho nem visibilidade desses botões. Por isso a grade segue o mesmo truque do Decursive:
   - os botões são criados e posicionados **fora de combate**, cada um preso a um unit token fixo: `target`, `focus` e `nameplate1` … `nameplateN` (`mouseover` fica de fora, porque muda o tempo todo);
   - durante o combate, o addon só mexe na **camada visual** (ícone, nome, barra de progresso, cor da borda, transparência), que não é protegida;
   - quando não há cast naquele token, o quadrado fica apagado (alpha baixo) e sem ícone. O clique continua existindo, mas não há mob castando ali.
   - Consequência: a ordem dos quadrados acompanha a ordem das placas de nome, não a urgência do cast. Ordenar por urgência em combate é impossível com botões seguros.
3. **O clique usa macro com o token do quadrado.** Cada botão tem `type = "macro"` e um `macrotext` gerado fora de combate, por exemplo `/cast [@nameplate3] Kick`. Isso permite condicionais avaliadas na hora do clique (postura, arma equipada, pet), que é o que o addon precisa para escolher um interrupt válido sem mexer no botão em combate. Exemplo de guerreiro:
   `/cast [@nameplate3,stance:3] Pummel; [@nameplate3,equipped:Shields] Shield Bash`
4. **Botão esquerdo e direito, como no Decursive.** Esquerdo = interrupt principal; direito = interrupt alternativo (outro feitiço, um stun ou o do pet). Configurável por classe na janela de opções. Assim o "interrupt válido para aquele tipo de mob" fica nas mãos do jogador nos casos que o addon não consegue decidir em combate, como chefes imunes a stun.
5. **"Válido para aquele mob"** no MVP significa:
   - o cast **pode** ser interrompido (`notInterruptible` falso). Se não pode, o quadrado mostra um escudo cinza e a borda fica cinza;
   - o mob está no alcance do interrupt (`IsSpellInRange`); se não está, o quadrado escurece;
   - o interrupt está fora de recarga; se não está, a grade mostra a recarga na alça;
   - para interrupts que são stun (ex.: Hammer of Justice, Bash), o tooltip avisa quando o mob é chefe (`UnitClassification == "worldboss"`), porque normalmente é imune.
6. **Quais mobs entram:** unidades hostis (`UnitCanAttack("player", u)`), vivas, em combate (`UnitAffectingCombat(u)`) e envolvidas com o jogador ou o grupo: com ameaça sobre alguém do grupo (`UnitThreatSituation`, quando existir) ou mirando alguém do grupo. Um mob castando longe, sem relação com o grupo, não aparece.
7. **Fonte dos casts:** `UnitCastingInfo` / `UnitChannelInfo` nos unit tokens, atualizados pelos eventos `UNIT_SPELLCAST_*`, `NAME_PLATE_UNIT_ADDED/REMOVED` e `PLAYER_TARGET_CHANGED` / `PLAYER_FOCUS_CHANGED`. Se o cliente do Forever não devolver casts de outras unidades (o Classic original não devolvia), entra a reserva pelo combat log (`SPELL_CAST_START`) com a duração do feitiço por `GetSpellInfo`. O card `H1.2` decide isso medindo no jogo antes de qualquer UI.
8. **Interrupts suportados no MVP** (verificar nomes e ranks no cliente durante o `H4.1`):

   | Classe | Esquerdo (padrão) | Direito (padrão) |
   |---|---|---|
   | Warrior | Pummel (Berserker) / Shield Bash (escudo) | Shield Bash |
   | Rogue | Kick | Gouge |
   | Shaman | Earth Shock (rank 1, mana barata) | — |
   | Mage | Counterspell | — |
   | Priest | Silence (talento) | — |
   | Warlock | Spell Lock do Felhunter (via pet) | — |
   | Druid | Bash (urso) | Feral Charge (urso) |
   | Paladin | Hammer of Justice (stun) | — |
   | Hunter | — (sem interrupt no vanilla; opcional Scatter Shot / Intimidation) | — |

   Classes sem interrupt ainda veem a grade (útil para avisar o grupo), mas o clique não faz nada e o tooltip diz isso.
9. **Escopo do MVP:** grade com alça, ícone, nome do mob, progresso do cast, cores de estado, tooltip, clique esquerdo/direito, configurações (tamanho, colunas, escala, trava, botões do mouse), comando `/fint`. **Fora do escopo:** chamar interrupt no chat do grupo, rotação de interrupts entre jogadores, sons, lista de feitiços "perigosos" por mob, localização. Ficam como ideias para uma fase 2.

## Riscos e pontos de atenção

- **API de casts do cliente 16001.** Se `UnitCastingInfo("nameplateN")` não funcionar para mobs, o addon depende do combat log, e aí só os mobs com placa de nome (ou alvo/foco) são clicáveis. O `H1.2` mede isso antes de tudo; as histórias seguintes têm os dois caminhos descritos.
- **Placas de nome desligadas.** Sem placas inimigas visíveis não existe `nameplateN`, e só `target` e `focus` ficam clicáveis. A grade avisa isso no primeiro combate e sugere ligar as placas (`V`).
- **Limite de placas.** O número de quadrados ligados a `nameplateN` é fixo (padrão 12, configurável até 40, mudado só fora de combate).
- **Combat lockdown.** Qualquer mudança de configuração, spec, postura nova aprendida ou talento feita em combate só vale no `PLAYER_REGEN_ENABLED`. O addon guarda uma fila "aplicar ao sair do combate" e avisa no chat.
- **Taint.** Nenhum código inseguro pode tocar os botões seguros em combate (nem `SetAlpha` direto no botão: a transparência vai num frame filho não protegido). Os testes verificam que nenhuma função chamada em combate mexe em atributos.
- **Termos do jogo.** O addon não automatiza nada: cada interrupt sai de um clique do jogador num botão seguro, como no Decursive. Nada de lançar sozinho, nem de escolher o alvo sem clique.
- **Nomes de feitiço localizados.** O `macrotext` usa o nome do feitiço; o addon resolve o nome a partir do ID com `GetSpellInfo(id)`, para funcionar em clientes não ingleses.

---

## Ordem de execução sugerida

```
E1 Fundação ─► H1.2 Sonda da API ─► E2 Rastreador de casts ─► E3 Grade ─► E4 Clique de interrupt ─► E5 Opções e release
                                                   │                          ▲
                                                   └── H4.1 Tabela de interrupts (pode começar junto com E2) ┘
```

1. H1.1 → H1.2 (validação em jogo obrigatória antes de seguir: define se a fonte é `UnitCastingInfo` ou combat log)
2. H2.1 → H2.2 (H2.2 só se a sonda mostrar que precisa; senão vira card opcional)
3. H3.1 → H3.2: depende do rastreador (H2.1)
4. H4.1 pode correr em paralelo com E2/E3 (só dados e testes); H4.2 depende de H3.1 (os botões) e H4.1; H4.3 depois de H4.2
5. E5 por último

**Total:** 5 épicos, 11 histórias, 31 sub-tarefas.

---

## Épico 1 — Fundação e sonda da API

**Objetivo:** o addon carrega no jogo e sabemos, medido no cliente do Forever, como ler os casts dos mobs.

### H1.1 — Repositório e esqueleto do addon

1. 🔍 `H1.1.1` **[Repo] Criar o repositório no GitHub**
   - Pasta local `forever-interrupts` já existe com este planejamento. `git init`, `README.md` curto, `LICENSE` (MIT), `.gitignore`, `.gitattributes`, `.editorconfig`.
   - Mesma proteção contra coautoria do Endgame BiS: `.claude/settings.json` com `attribution` vazio e hook `.githooks/commit-msg`.
   - Criar no GitHub (`gh repo create`, público ou privado a decidir) **só com confirmação do usuário**.
   - **Aceite:** `main` com o commit inicial; nenhum arquivo do Decursive.
   - **Notas de execução:** `git init` local com `main` e o hook ativado (`core.hooksPath`). Repositório criado no GitHub com `gh repo create --public --source=.` depois da confirmação do usuário; `main` e `feature/h1-fundacao` enviadas. A H1 inteira está nessa branch, um commit por história.
2. 🔍 `H1.1.2` **[Addon] Esqueleto: `.toc`, namespace, eventos e SavedVariables**
   - `ForeverInterrupts/ForeverInterrupts.toc`: `Interface: 16001`, `SavedVariables: ForeverInterruptsDB`, `SavedVariablesPerCharacter: ForeverInterruptsChar`.
   - `Core.lua`: `ns.Print`, barramento `ns.On/Off/Fire`, `ns.RegisterEvent` tolerante a evento desconhecido, defaults no `ADDON_LOADED`, log de depuração em SavedVariables (`/fint log on|off|show|clear`, mesmo desenho do Endgame BiS).
   - `Commands.lua`: `/fint` (abre/fecha a grade), `/fint lock`, `/fint reset`.
   - **Aceite:** carrega sem erro com `scriptErrors 1` e imprime a versão no login.
   - **Notas de execução:** `/fint lock` e `/fint reset` ficaram para o `H3.1.1`, porque ainda não há grade para travar ou reposicionar. `/fint` sem subcomando mostra a ajuda até lá. O Core ganhou `ns.InCombat()` e `ns.Join(...)` (retornos em texto, usado pela sonda).
3. 🔍 `H1.1.3` **[Repo] Testes fora do jogo**
   - `tests/run.lua`, `tests/wow_stubs.lua` (widgets falsos, eventos, `InCombatLockdown` controlável, `UnitCastingInfo` e `UnitChannelInfo` falsos por token), script `tests/run.sh` para o WSL.
   - **Aceite:** um teste de carga do addon passa; `luac -p` em todos os arquivos.
   - **Notas de execução:** os stubs carregam os arquivos na ordem do `.toc`, simulam unidades por token (`opts.units`), o combat log (`state.cleu`), `InCombatLockdown` (`state.combat`) e o relógio com `OnUpdate` (`stubs.Advance`). 17 testes (8 do Core, 9 da sonda).
4. 🔍 `H1.1.4` **[Repo] Script de link para teste local**
   - `tools/link-addon.ps1` cria a junction em `AddOns\ForeverInterrupts`, recusando se já houver uma pasta real.
   - **Aceite:** `/reload` reflete o repositório.

### H1.2 — Sonda da API de casts

1. 🔍 `H1.2.1` **[Addon] Comando `/fint probe`**
   - Liga por 60 s um registro no log de: `UNIT_SPELLCAST_START/CHANNEL_START/STOP/INTERRUPTED` com o token recebido; o retorno completo de `UnitCastingInfo`/`UnitChannelInfo` para `target` e cada `nameplateN` (inclusive a posição de `notInterruptible`); `NAME_PLATE_UNIT_ADDED/REMOVED`; `COMBAT_LOG_EVENT_UNFILTERED` com `SPELL_CAST_START`; e se existem `UnitThreatSituation`, `C_NamePlate.GetNamePlates`, `IsSpellInRange`, `GetSpellCooldown`/`C_Spell`.
   - No fim, imprime um resumo: "casts de mobs por unit token: sim/não; notInterruptible: sim/não; placas: N".
   - **Aceite:** o resumo aparece no chat e o detalhe fica no SavedVariables.
   - **Notas de execução:** `/fint probe [segundos]` (padrão 60, de 5 a 600), `/fint probe stop` e `/fint probe show`. Além dos eventos, a sonda lê `UnitCastingInfo`/`UnitChannelInfo` a cada 0,2 s em `target`, `focus`, `mouseover` e `nameplate1..40`, para pegar casts mesmo se os eventos não chegarem. Guarda até 200 amostras e o resumo em `ForeverInterruptsDB.probe`; com `/fint log on`, as amostras também vão para o log. O resumo termina com um veredito: unit token, combat log ou "repita contra um caster".
2. ⬜ `H1.2.2` **[Repo] Registrar o resultado e decidir a fonte**
   - Rodar a sonda em combate contra mobs que castam (ex.: casters de Stratholme/Scholomance ou qualquer humanoide caster). Anotar o resultado em "Ajustes da revisão em jogo" deste arquivo e marcar a decisão 7 como confirmada ou trocada.
   - **Aceite:** decisão registrada; H2.2 marcado como necessário ou opcional.

---

## Épico 2 — Rastreador de casts

**Objetivo:** o addon sabe, a cada momento, quais mobs em combate com o grupo estão castando o quê, até quando e se dá para interromper (verificável com `/fint list`).

### H2.1 — Rastreador por unit token

1. ⬜ `H2.1.1` **[Addon] `Units.lua`: tokens vigiados e filtro de mobs**
   - Lista de tokens: `target`, `focus`, `nameplate1..N` (N das opções). Funções `Units.IsRelevant(token)` (decisão 6) e `Units.Guid(token)`; um mesmo mob visto por dois tokens (alvo e placa) conta uma vez, pelo GUID, preferindo o token da placa.
   - **Aceite:** testes com tokens falsos cobrindo hostil/amigável, morto, fora de combate e duplicado por GUID.
2. ⬜ `H2.1.2` **[Addon] `Casts.lua`: estado dos casts**
   - Tabela `casts[guid] = {token, spellId, name, icon, startMs, endMs, channel, notInterruptible, mobName}` atualizada por `UNIT_SPELLCAST_START/DELAYED/STOP/FAILED/INTERRUPTED/SUCCEEDED`, `CHANNEL_START/UPDATE/STOP`, `NAME_PLATE_UNIT_ADDED/REMOVED`, `PLAYER_TARGET_CHANGED`, `PLAYER_FOCUS_CHANGED` e `PLAYER_REGEN_ENABLED` (limpa tudo ao sair do combate).
   - Mensagem interna `CASTS_CHANGED` para a UI redesenhar.
   - **Aceite:** testes simulando início, atraso, fim, interrupção, canalização e troca de placa.
3. ⬜ `H2.1.3` **[Addon] `/fint list`**
   - Imprime os casts ativos: mob, feitiço, tempo restante, interrompível, token.
   - **Aceite:** em jogo, a lista bate com o que se vê nas placas.
4. ⬜ `H2.1.4` **[Repo] Testes do rastreador** (cenários de grupo: dois mobs castando, um sem placa, um não interrompível).

### H2.2 — Reserva pelo combat log *(só se a sonda pedir)*

1. ⬜ `H2.2.1` **[Addon] `CombatLog.lua`**
   - `SPELL_CAST_START` de origem hostil cria o cast por GUID com duração de `GetSpellInfo`; `SPELL_CAST_SUCCESS/FAILED`, `SPELL_INTERRUPT` e `UNIT_DIED` encerram. O cast se liga a um token quando algum token vigiado tiver aquele GUID.
   - Casts sem token aparecem na grade numa área separada, **sem clique** (não há como mirar).
   - **Aceite:** testes com eventos de combat log falsos.
2. ⬜ `H2.2.2` **[Addon] Mesclar as duas fontes** (o unit token vence quando os dois existem).

---

## Épico 3 — Grade no estilo Decursive

**Objetivo:** uma grade móvel de quadrados, um por mob vigiado, que acende com o ícone do feitiço e o nome do mob quando ele começa um cast.

### H3.1 — Quadrados e alça

1. ⬜ `H3.1.1` **[Addon] `Theme.lua` e `Grid.lua`: alça e layout**
   - Alça pequena (texto "FI" e um ponto de status) que arrasta a grade, com clique direito para travar e abrir opções. Posição, escala, colunas e tamanho do quadrado salvos em `ForeverInterruptsDB`.
   - Layout só aplicado fora de combate; em combate, a mudança entra na fila do `PLAYER_REGEN_ENABLED`.
   - **Aceite:** a grade aparece, arrasta, trava e lembra a posição depois do `/reload`.
2. ⬜ `H3.1.2` **[Addon] Botões seguros por token**
   - Um `Button` com `SecureActionButtonTemplate` por token vigiado, criado fora de combate e nunca mexido em combate. Por cima dele, um frame **não protegido** com a parte visual.
   - **Aceite:** teste garantindo que nenhuma chamada feita com `InCombatLockdown() == true` mexe em `SetAttribute`, `SetPoint`, `Show`, `Hide` ou `SetAlpha` do botão seguro.
3. ⬜ `H3.1.3` **[Addon] Visual do quadrado**
   - Ícone do feitiço preenchendo o quadrado, nome do mob numa faixa embaixo (cortado com reticências), barra fina de progresso do cast (canalização esvazia ao contrário), tempo restante no canto.
   - Bordas: vermelha = cast interrompível; cinza com escudo = não interrompível; amarela piscando suave quando falta menos de 0,5 s; quadrado sem cast fica apagado (alpha 0,25, sem ícone).
   - **Aceite:** em jogo, um mob castando acende o quadrado da placa dele com o ícone e o nome certos.
4. ⬜ `H3.1.4` **[Addon] Atualização eficiente**
   - Redesenho por `CASTS_CHANGED` mais um `OnUpdate` só para as barras e o tempo, a no máximo 20 Hz, desligado quando não há cast.
   - **Aceite:** sem custo de CPU perceptível fora de combate (`/fint debug` mostra 0 atualizações por segundo).

### H3.2 — Tooltip e lista em texto

1. ⬜ `H3.2.1` **[Addon] Tooltip do quadrado**
   - Mob (nível, classificação), feitiço, tempo restante, se é interrompível, o que o clique esquerdo e o direito vão lançar, e os avisos (fora de alcance, em recarga, chefe imune a stun).
2. ⬜ `H3.2.2` **[Addon] Lista em texto opcional** (como a "live list" do Decursive): linhas "Mob — Feitiço — 1,2 s" abaixo da grade, ligada nas opções.

---

## Épico 4 — Clique que lança o interrupt

**Objetivo:** clicar num quadrado aceso interrompe o cast daquele mob com o feitiço certo da classe.

### H4.1 — Tabela de interrupts

1. ⬜ `H4.1.1` **[Addon] `Data/Interrupts.lua`**
   - Por classe: lista de entradas `{spellId, kind = "interrupt"|"stun"|"pet", condition = "stance:3"|"equipped:Shields"|"pet:Felhunter"|nil, button = "left"|"right"}` conforme a decisão 8. IDs conferidos no cliente.
2. ⬜ `H4.1.2` **[Addon] `Interrupts.lua`: o que o jogador sabe**
   - Filtra pelos feitiços conhecidos (`IsSpellKnown`, `IsPlayerSpell` ou o livro de feitiços; para o pet, `IsSpellKnown(id, true)`), resolve nomes com `GetSpellInfo` e monta, por botão do mouse, a linha de macro com condicionais.
   - Recalcula em `SPELLS_CHANGED`, `PLAYER_TALENT_UPDATE`/`CHARACTER_POINTS_CHANGED` e `UNIT_PET` (só aplica fora de combate).
3. ⬜ `H4.1.3` **[Repo] Testes por classe** (guerreiro com e sem escudo, ladino, xamã, warlock com e sem Felhunter, caçador sem interrupt).

### H4.2 — Clique seguro

1. ⬜ `H4.2.1` **[Addon] Gerar o `macrotext` por quadrado**
   - Para cada token e botão: `type1 = "macro"`, `macrotext1 = "/cast [@nameplate3,cond] Nome; [@nameplate3,cond2] Nome2"`; o mesmo para `type2`/`macrotext2`. Também `/stopcasting` no início para casters (opcional nas opções), porque um interrupt não sai se o jogador estiver castando.
   - **Aceite:** testes do texto gerado para cada classe.
2. ⬜ `H4.2.2` **[Addon] Aplicar fora de combate e fila**
   - `Secure.Apply()` só roda sem `InCombatLockdown()`; senão marca pendente e roda no `PLAYER_REGEN_ENABLED`, avisando no chat uma vez.
3. ⬜ `H4.2.3` **[Addon] Clique em quadrado apagado**
   - Como o botão seguro não pode ser desligado em combate, um clique num quadrado sem cast ainda lançaria o interrupt no mob da placa. Opção padrão: a macro inclui a condicional `[@token,harm,nodead]`, e o visual deixa claro que o quadrado está vazio; registrar na validação se isso basta ou se o jogador prefere "só clicar com o quadrado aceso".

### H4.3 — Estados de recarga, alcance e imunidade

1. ⬜ `H4.3.1` **[Addon] Recarga e alcance**
   - Recarga do interrupt principal mostrada na alça (espiral ou número); quadrado fora de alcance (`IsSpellInRange(nome, token) == 0`) fica escurecido.
2. ⬜ `H4.3.2` **[Addon] Não interrompível e chefes**
   - Escudo cinza para `notInterruptible`; aviso no tooltip para stun contra chefe. Sem bloqueio do clique (impossível em combate), só sinalização.

---

## Épico 5 — Opções e release

### H5.1 — Configurações

1. ⬜ `H5.1.1` **[Addon] Janela de opções** (`/fint options` e clique direito na alça): tamanho do quadrado, colunas, escala, número de placas vigiadas, trava, mostrar alvo/foco, lista em texto, `/stopcasting`, e qual interrupt vai em cada botão do mouse.
2. ⬜ `H5.1.2` **[Addon] Botão no minimapa / compartimento de addons** (abrir opções, mostrar/ocultar a grade).

### H5.2 — Documentação e validação

1. ⬜ `H5.2.1` **[Repo] README** com o que o addon faz, como ligar as placas inimigas e as limitações de combate (decisão 2).
2. ⬜ `H5.2.2` **[Repo] CI** (testes + `luac -p` no GitHub Actions) e release por tag empacotando `ForeverInterrupts/`.
3. ⬜ `H5.2.3` **[Repo] `docs/validacao.md`**: checklist em jogo por classe (um caster, um melee, um warlock com pet), grupo com vários casters, placas desligadas, troca de postura em combate, `/reload` em combate.

---

# Ajustes da revisão em jogo

*(vazio: registrar aqui o resultado da sonda `H1.2` e os ajustes da revisão)*
