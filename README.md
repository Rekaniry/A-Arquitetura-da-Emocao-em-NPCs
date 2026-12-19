# A Arquitetura da Emoção em NPCs / The Architecture of Emotion in NPCs

![Godot Engine](https://img.shields.io/badge/Godot%20Engine-4.7.2-478CBF?logo=godotengine&logoColor=white)
![GDScript](https://img.shields.io/badge/Language-GDScript-478CBF)
![Python](https://img.shields.io/badge/Data%20Analysis-Python%203-3776AB?logo=python&logoColor=white)
![Institution](https://img.shields.io/badge/PUC--Rio-Computer%20Science-003366)
![License](https://img.shields.io/badge/License-See%20LICENSE-green)

**Idioma / Language:** [🇧🇷 Português (PT-BR)](#pt-br) | [🇺🇸 English (EN)](#en-us)

---

<a id="pt-br"></a>

# 🇧🇷 Versão em Português (PT-BR)

**A Arquitetura da Emoção em NPCs: Um Modelo Neuroquímico de Sete Camadas Integrando Impulsos Biológicos, Personalidade, Sexo Biológico, Cultura, Clima, Estresse Ambiental e Afinidade Social Validado por Ablação Fatorial, Sensibilidade Paramétrica e Análise Longitudinal**

> **Projeto Final II de Graduação (TCC)** — Departamento de Informática, Centro Técnico Científico (CTC), Pontifícia Universidade Católica do Rio de Janeiro (**PUC-Rio**), Dezembro de 2026.  
> **Autor:** Felipe de Aragão Falcão  
> **Orientador:** Prof. Augusto Cesar Espíndola Baffa  
> **Coorientador:** Luís Fernando Teixeira Bicalho

## Sumário

- [Visão Geral](#pt-visao-geral)
- [Arquitetura Computacional](#pt-arquitetura)
  - [Núcleo Neuroquímico e Mapeamento de Plutchik](#pt-nucleo)
  - [As Sete Camadas Moduladoras (C1–C7)](#pt-camadas)
  - [As Dez Zonas Ecológicas](#pt-zonas)
- [Protocolo de Validação Experimental](#pt-validacao)
- [Principais Resultados Empíricos](#pt-resultados)
- [Estrutura do Repositório](#pt-estrutura)
- [Como Executar](#pt-como-executar)
- [Relatório Completo](#pt-relatorio)
- [Como Citar](#pt-citar)
- [Licença](#pt-licenca)

---

<a id="pt-visao-geral"></a>

## Visão Geral

Personagens Não-Jogáveis (NPCs) baseados exclusivamente em roteiros fixos ou em regras homogêneas de redução de impulsos tendem a reagir de forma idêntica diante dos mesmos estímulos ambientais. Este projeto propõe e valida uma **arquitetura neurocomputacional unificada** para agentes autônomos em ambientes multiagente espacialmente explícitos, capaz de gerar heterogeneidade comportamental, coerência afetiva e redes sociais emergentes sem redundância funcional entre módulos.

O modelo acopla **sete camadas moduladoras** — três intrínsecas ao indivíduo e quatro contextuais — a um **núcleo neuroquímico contínuo tripartite** baseado no **Cubo de Emoções de Lövheim** (Dopamina, Serotonina e Noradrenalina), com mapeamento radial volumétrico sobre **25 estados discretos da Roda de Emoções de Plutchik** e seleção hierárquica de metas em **10 zonas ecológicas** no **Godot Engine 4.7.2**.

---

<a id="pt-arquitetura"></a>

## Arquitetura Computacional

<a id="pt-nucleo"></a>

### Núcleo Neuroquímico e Mapeamento de Plutchik

O estado afetivo contínuo de cada agente é representado pelo vetor monoaminérgico normalizado $\vec{NT}(t) = [DA(t),\; 5\text{-HT}(t),\; NA(t)]^T \in [0, 1]^3$, centrado no equilíbrio homeostático $\vec{\beta}_{\text{base}} = [0{,}50;\; 0{,}50;\; 0{,}50]^T$ com ganhos basais assimétricos ($\alpha_{DA} = 0{,}25$, $\alpha_{5\text{-HT}} = 0{,}15$ e $\alpha_{NA} = 0{,}35$).

A dinâmica interna combina:
- **DNA Comportamental individual (10 parâmetros):** cinco traços OCEAN, duas dimensões culturais de Hofstede, multiplicador de reatividade por sexo biológico ($M_{\text{sex}}$), multiplicador metabólico alimentar ($M_{\text{fome}} \in [0{,}80;\; 1{,}20]$) e limiar individual de pressão de sono ($\theta_{\text{sono}} \in [0{,}15;\; 0{,}50]$).
- **Contenção e amortecimento de borda:** deslocamento conjunto das sete camadas limitado a $c_{\max} = \pm 0{,}15$ e fator progressivo $F_{\text{borda}}$ que desacelera a aproximação perto de $0{,}0$ e $1{,}0$, impedindo travamento artificial nos vértices do cubo.
- **Inércia afetiva e eventos fásicos:** retorno à homeostase mais lento que a ativação ($p_{\text{rec}} = 0{,}25$ na vigília; $0{,}60$ no repouso), choques emocionais probabilísticos, ruminação depressiva, contágio afetivo e congelamento motor defensivo (*Panic Freeze* e *Orienting Freeze*).
- **Classificação radial volumétrica (25 estados):** a partir da distância euclidiana $d(t)$ ao centro do cubo, o agente é mapeado em **Homeostase** ($d < 0{,}16$) ou em uma das oito famílias de Plutchik em três cascas de intensidade — **Leve** ($d \in [0{,}16;\; 0{,}53]$), **Média** ($d \in (0{,}53;\; 0{,}70]$) e **Intensa** ($d > 0{,}70$) — preservando empiricamente a geometria cônica da Roda de Plutchik.

<a id="pt-camadas"></a>

### As Sete Camadas Moduladoras (C1–C7)

| Camada | Tipo | Módulo | Descrição Funcional |
| :--- | :--- | :--- | :--- |
| **C1** | Intrínseca | **Impulsos Biológicos Primários (*Drives*)** | Fome, Energia/Sono (regulação circadiana bifásica), Socialização e Segurança com precedência hierárquica ($k_{\text{seg}} > k_{\text{ener}} > k_{\text{fome}} > k_{\text{soc}}$) e vitalidade orgânica $V(t) \in [0, 1]$. |
| **C2** | Intrínseca | **Personalidade (OCEAN)** | Abertura ($O$), Conscienciosidade ($C$), Extroversão ($E$), Amabilidade ($A$) e Neuroticismo ($N$) operando como filtros disposicionais contínuos em todos os contextos. |
| **C3** | Contextual | **Dimensões Culturais (Hofstede)** | Evitação da Incerteza ($UAI$) e Coletivismo ($COL$), modulando avaliação de risco, ambiguidade, cooperação e custo hedônico do isolamento. |
| **C4** | Contextual | **Clima e Fotoperíodo** | Temperatura ambiente ($T_{\text{amb}}$), radiação solar ($L$) e umidade relativa ($U$) acopladas ao ciclo circadiano de 24 h ($1.200\text{ s}$ simulados) com nebulosidade e precipitação estocásticas. |
| **C5** | Contextual | **Estressores Ambientais Locais** | Ruído por densidade de vizinhos ($R_{\text{local}}$), poluição atmosférica dinâmica em grade espacial $5 \times 4$ ($P_{\text{setor}}$) e ameaça física iminente ($A_{\text{iminente}}$). |
| **C6** | Intrínseca | **Sexo Biológico** | Multiplicador de reatividade simpato-adrenérgica ($M_{\text{sex}} \in \{1{,}0;\; 1{,}1\}$) atuando seletivamente sobre o eixo noradrenérgico ($NA$). |
| **C7** | Contextual | **Afinidade Social Direcional** | Matriz assimétrica entre pares ($A_{ij} \in [-1, +1]$) inicializada por homofilia psicológica/cultural, com atualizações contextuais amortecidas próximo às bordas, arrefecimento passivo ($\gamma_{\text{aff}} = 0{,}00018\text{ s}^{-1}$) e contágio emocional. |

<a id="pt-zonas"></a>

### As Dez Zonas Ecológicas

O ecossistema bidimensional contínuo ($1.920 \times 1.080\text{ px}$, povoado por $N_{\text{ag}} = 12$ agentes autônomos) instancia periodicamente dez categorias de zonas ecológicas de estímulo e ação:

| ID | Zona Ecológica | Família Plutchik Base | Vetor Característico $(DA;\; 5\text{-HT};\; NA)$ | Ocupação | Duração Nominal |
| :-: | :--- | :--- | :---: | :-: | :-: |
| 1 | **Nutrição** (`NUTRITION`) | Alegria | $[0{,}85;\; 0{,}80;\; 0{,}20]$ | 1–2 | 25,0 s |
| 2 | **Refúgio** (`SAFETY_HAVEN`) | Confiança | $[0{,}20;\; 0{,}90;\; 0{,}10]$ | 1–2 | 45,0 s |
| 3 | **Alarme** (`FEAR_ALARM`) | Medo | $[0{,}80;\; 0{,}15;\; 0{,}20]$ | 1–2 | 15,0 s |
| 4 | **Exploração** (`EXPLORATION`) | Surpresa | $[0{,}85;\; 0{,}85;\; 0{,}80]$ | 1–2 | 20,0 s |
| 5 | **Privação** (`DEPRIVATION`) | Tristeza | $[0{,}15;\; 0{,}10;\; 0{,}20]$ | 1–2 | 30,0 s |
| 6 | **Repulsão** (`REPULSION`) | Nojo | $[0{,}20;\; 0{,}80;\; 0{,}85]$ | 1–2 | 20,0 s |
| 7 | **Obstáculo** (`OBSTACLE`) | Raiva | $[0{,}85;\; 0{,}15;\; 0{,}85]$ | 1–2 | 30,0 s |
| 8 | **Vigilância** (`EXPECTATION`) | Antecipação | $[0{,}15;\; 0{,}15;\; 0{,}90]$ | 1 (+ perímetro) | 30,0 s |
| 9 | **Convívio Social** (`SOCIAL_NEUTRAL`) | Regulação Central (Mista) | $[0{,}62;\; 0{,}68;\; 0{,}38]$ | 2–6 | 75,0 s |
| 10 | **Repouso e Sono** (`SLEEP_REST`) | Fisiológica / Circadiana | $[0{,}20;\; 0{,}70;\; 0{,}10]$ | 1 | 15,0–480,0 s |

---

<a id="pt-validacao"></a>

## Protocolo de Validação Experimental

O modelo foi validado em **800 execuções independentes** (**9.600 agentes simulados**) organizadas em três etapas complementares (motor de física a $240\text{ Hz}$ e execução acelerada em $500\times$ sem renderização):

1. **Etapa 1 — Ablação Fatorial Completa ($2^7$):** todas as $2^7 = 128$ combinações binárias das sete camadas $\times 5$ sementes $= \mathbf{640\text{ execuções}}$ ($7.680$ agentes; $2.296.320$ registros após 4 dias de aquecimento, coletados do Dia 5 ao Dia 10 a cada $\Delta t_{\text{log}} = 20\text{ s}$). Analisada por **ANOVA fatorial $2^7$** (7 efeitos principais + 21 interações de segunda ordem, $\text{df}_{\text{erro}} = 611$, tamanho de efeito $\eta_p^2$) e **42 testes $t$ de Welch** pareados ($d$ de Cohen).
2. **Etapa 2 — Análise de Sensibilidade Paramétrica Local (OFAT $\pm 20\%$):** perturbações individuais de $-20\%$ e $+20\%$ em seis coeficientes críticos ($k_{\text{fome,decay}}$, $k_{\text{ener,decay}}$, $k_{\text{seg,decay}}$, $k_{\text{soc,decay}}$, $c_{\max}$ e $\gamma_{\text{aff}}$), totalizando 13 condições $\times 10$ sementes $= \mathbf{130\text{ execuções}}$ ($1.560$ agentes), avaliadas por **36 testes $t$ de Welch** frente ao baseline calibrado.
3. **Etapa 3 — Validação Longitudinal de Longo Horizonte (100 Dias):** $\mathbf{30\text{ execuções}}$ da arquitetura completa (`Config_ID = 127`) ao longo de 100 dias simulados contínuos ($360$ agentes; $426.216$ registros consolidados a cada $\Delta t_{\text{log}} = 100\text{ s}$) para verificar estacionariedade neuroquímica, fisiológica e social.

---

<a id="pt-resultados"></a>

## Principais Resultados Empíricos

### Desempenho do Modelo Completo (`Config_ID = 127`, `1111111`)

| Indicador | Horizonte de 10 Dias (Etapa 1) | Horizonte de 100 Dias (Etapa 3) |
| :--- | :---: | :---: |
| **Execuções / Agentes** | 5 execuções (60 agentes) | 30 execuções (360 agentes) |
| **Taxa de Sobrevivência Final** | **95,0% ± 4,6%** (57/60) | **51,67%** (186/360) |
| **Cobertura de Estados Emocionais** | **25 / 25** | **25 / 25** |
| **Entropia Estendida ($H_{\text{est}}$, amostra viva)** | **4,158 bits** (0,895 norm.) | **4,259 bits** (0,917 norm.) |
| **Entropia Primária Normalizada ($H_{\text{prim,norm}}$)** | **0,893** | **0,937** |
| **Hierarquia Cônica (Leve / Média / Intensa / Homeostase)** | 50,7% / 32,0% / 15,5% / 1,8% | 54,7% / 32,07% / 11,43% / 1,8% |
| **Médias Neuroquímicas ($DA$ / $5\text{-HT}$ / $NA$)** | 0,460 / 0,397 / 0,590 | **0,496 / 0,485 / 0,503** |
| **Saturação nas Bordas Neuroquímicas ($\le 0{,}01$ ou $\ge 0{,}99$)** | $< 10\%$ em todos os eixos | 8,1% ($DA$) / 4,8% ($5\text{-HT}$) / 5,6% ($NA$) |
| **Rede Social (Aliados / Neutros / Rivais)** | 55,3% / 11,4% / 33,3% | 49,7% / 26,3% / 23,9% |
| **Assimetria Relacional Média ($\lvert A_{ij} - A_{ji} \rvert$)** | **0,473** (sat. extrema: 8,9%) | **0,654** (sat. extrema: 31,4%) |

### Síntese das Evidências Estatísticas

- **Não Redundância das 7 Camadas (ANOVA $2^7$, $N = 640$):** todas as sete camadas apresentam contribuições estatisticamente significativas ($p < 0{,}05$) em seus respectivos alvos funcionais:
  - **C1 (Impulsos):** domina sobrevivência ($\eta_p^2 = 0{,}9980$), transições de impulso ($\eta_p^2 = 0{,}9962$), cobertura ($\eta_p^2 = 0{,}6323$) e viabilização da polarização social ($\eta_p^2 = 0{,}9041$).
  - **C7 (Afinidade Social):** governa a polarização social ($\eta_p^2 = 0{,}9856$) e introduz realismo de conflito na sobrevivência ($\eta_p^2 = 0{,}0339$, $p < 0{,}0001$).
  - **C2 (OCEAN):** modera a hiperpolarização social ($\eta_p^2 = 0{,}5474$) e expande cobertura ($\eta_p^2 = 0{,}1887$) e entropia estendida ($\eta_p^2 = 0{,}1347$).
  - **C3 (Hofstede):** modula significativamente a polarização social ($\eta_p^2 = 0{,}0589$, $p < 0{,}0001$) e a sobrevivência ($p = 0{,}0434$).
  - **C5 (Estressores Ambientais):** concentra a distribuição em estados aversivos e de alerta, impactando entropia primária ($p = 0{,}0025$), estendida ($p = 0{,}0126$) e estados ativos ($p = 0{,}0169$).
  - **C6 (Sexo Biológico):** eleva seletivamente a entropia estendida ($p = 0{,}0396$) e as transições de impulso ($p = 0{,}0087$) sem distorcer polarização social ou sobrevivência.
  - **C4 (Clima):** atua em interação significativa com os impulsos primários sobre a entropia estendida ($C_1 \times C_4$: $p = 0{,}0432$) e eleva a busca por segurança sob ciclos circadianos e meteorológicos.
- **Robustez Paramétrica (Sensibilidade $\pm 20\%$):** estabilidade estatística confirmada em **34 de 36 testes $t$ de Welch (94,4%, $p > 0{,}05$)**. As únicas variações significativas ocorreram na sobrevivência ao acelerar em $+20\%$ a taxa basal de fome ($p = 0{,}032$) ou a perda de segurança ($p = 0{,}019$), preservando intactas a diversidade emocional e a polarização social.

---

<a id="pt-estrutura"></a>

## Estrutura do Repositório

```text
A-Arquitetura-da-Emocao-em-NPCs/
├── src/                                  # Projeto Godot Engine 4.7.2
│   ├── project.godot                     # Configuração principal do projeto
│   ├── scenes/
│   │   ├── simulation_world.tscn         # Cena principal do ecossistema multiagente
│   │   ├── npc.tscn                      # Cena do agente autônomo
│   │   └── stimulus_zone.tscn            # Cena das zonas ecológicas de estímulo
│   ├── scripts/
│   │   ├── npc.gd                        # Núcleo neuroquímico, 7 camadas, Plutchik e decisão
│   │   ├── simulation_world.gd           # Ciclo circadiano, clima, grade de poluição e zonas
│   │   ├── stimulus_zone.gd              # Regras situacionais das 10 zonas e choques fásicos
│   │   ├── GlobalSettings.gd             # Parâmetros globais, chaves C1–C7 e modo headless
│   │   └── DataCollector.gd              # Exportação de logs temporais de alta frequência (CSV)
│   └── images/                           # Sprites e ícones da interface de inspeção
├── results/                              # Datasets CSV consolidados e gráficos de referência
├── unificar_logs.py                      # Consolidação dos CSVs gerados pelas baterias
├── analise_ablacao_anova.py              # ANOVA fatorial 2^7, eta_p^2 e mapa de calor
├── analise_pairwise.py                   # Comparações pareadas (testes t de Welch e d de Cohen)
├── analise_sensibilidade.py              # Análise OFAT (±20%) e validação de estabilidade
├── analise_dataset_unificado.py          # Estatísticas agregadas de 10 e 100 dias
├── analise_emotions.py                   # Entropia de Shannon, cobertura e hierarquia cônica
├── analise_needs.py                      # Evolução temporal e intervalos gaussianos das necessidades
├── Relatório de Projeto Final 2 Felipe de Aragão Falcão 2120360.pdf
├── LICENSE
└── README.md
```

---

<a id="pt-como-executar"></a>

## Como Executar

### 1. Clonar o repositório

```bash
git clone [https://github.com/Rekaniry/A-Arquitetura-da-Emocao-em-NPCs.git](https://github.com/Rekaniry/A-Arquitetura-da-Emocao-em-NPCs.git)
cd A-Arquitetura-da-Emocao-em-NPCs
```

### 2. Executar a simulação no Godot Engine 4.7.2

1. Abra o **Godot Engine 4.7.2**.
2. Clique em **Importar** e selecione o arquivo `src/project.godot`.
3. Execute a cena principal (`src/scenes/simulation_world.tscn`) para inspeção visual interativa ($50\times$) ou ajuste os parâmetros de bateria experimental, chaves das camadas ($C_1$–$C_7$) e modo sem renderização (`no_render_training = true`, $500\times$) em `src/scripts/GlobalSettings.gd`.

### 3. Executar os scripts de análise estatística (Python 3)

Instale as dependências necessárias:

```bash
pip install numpy pandas scipy matplotlib seaborn
```

Execute os scripts na raiz do repositório conforme a etapa de análise desejada:

```bash
python unificar_logs.py
python analise_ablacao_anova.py
python analise_pairwise.py
python analise_sensibilidade.py
python analise_dataset_unificado.py
python analise_emotions.py
python analise_needs.py
```

---

<a id="pt-relatorio"></a>

## Relatório Completo

A formalização matemática integral (Equações 1 a 216), as matrizes paramétricas das dez zonas ecológicas, todas as 128 configurações da ablação fatorial e a discussão detalhada das hipóteses $H_1$–$H_5$ estão disponíveis no documento completo incluído neste repositório:

- [`Relatório de Projeto Final 2 Felipe de Aragão Falcão 2120360.pdf`](Relat%C3%B3rio%20de%20Projeto%20Final%202%20Felipe%20de%20Arag%C3%A3o%20Falc%C3%A3o%202120360.pdf) *(164 páginas)*

---

<a id="pt-citar"></a>

## Como Citar

Se este código, modelo matemático ou protocolo experimental for útil em sua pesquisa, utilize a referência BibTeX abaixo:

```bibtex
@thesis{falcao2026arquitetura,
  author      = {Falcão, Felipe de Aragão},
  title       = {A Arquitetura da Emoção em NPCs: Um Modelo Neuroquímico de Sete Camadas Integrando Impulsos Biológicos, Personalidade, Sexo Biológico, Cultura, Clima, Estresse Ambiental e Afinidade Social Validado por Ablação Fatorial, Sensibilidade Paramétrica e Análise Longitudinal},
  school      = {Pontifícia Universidade Católica do Rio de Janeiro (PUC-Rio)},
  department  = {Departamento de Informática},
  type        = {Relatório de Projeto Final II de Graduação},
  address     = {Rio de Janeiro, RJ, Brasil},
  year        = {2026},
  month       = {December},
  url         = {[https://github.com/Rekaniry/A-Arquitetura-da-Emocao-em-NPCs](https://github.com/Rekaniry/A-Arquitetura-da-Emocao-em-NPCs)}
}
```

---

<a id="pt-licenca"></a>

## Licença

Este projeto é distribuído sob os termos descritos no arquivo [`LICENSE`](LICENSE).

---
---

<a id="en-us"></a>

# 🇺🇸 English Version (EN)

**The Architecture of Emotion in NPCs: A Seven-Layer Neurochemical Model Integrating Biological Drives, Personality, Biological Sex, Culture, Climate, Environmental Stress, and Social Affinity Validated via Factorial Ablation, Sensitivity Analysis, and Longitudinal Study**

> **Undergraduate Senior Thesis (Final Project II)** — Department of Informatics, Center for Science and Technology (CTC), Pontifical Catholic University of Rio de Janeiro (**PUC-Rio**), December 2026.  
> **Author:** Felipe de Aragão Falcão  
> **Advisor:** Prof. Augusto Cesar Espíndola Baffa  
> **Co-Advisor:** Luís Fernando Teixeira Bicalho

## Table of Contents

- [Overview](#en-overview)
- [Computational Architecture](#en-architecture)
  - [Neurochemical Core and Plutchik Mapping](#en-core)
  - [The Seven Modulatory Layers (C1–C7)](#en-layers)
  - [The Ten Ecological Zones](#en-zones)
- [Experimental Validation Protocol](#en-validation)
- [Main Empirical Results](#en-results)
- [Repository Structure](#en-structure)
- [How to Run](#en-how-to-run)
- [Full Thesis Report](#en-report)
- [Citation](#en-citation)
- [License](#en-license)

---

<a id="en-overview"></a>

## Overview

Non-Player Characters (NPCs) driven solely by static scripts or homogeneous drive-reduction rules tend to react identically to the same environmental stimuli. This project proposes and validates a **unified neurocomputational architecture** for autonomous agents in spatially explicit multi-agent environments, designed to produce behavioral heterogeneity, affective coherence, and emergent social networks without functional overlap across modules.

The model couples **seven modulatory layers** — three intrinsic and four contextual — to a **continuous tripartite neurochemical core** grounded in **Lövheim's Cube of Emotion** (Dopamine, Serotonin, and Noradrenaline), with volumetric radial mapping onto **25 discrete states of Plutchik's Wheel of Emotions** and hierarchical goal selection across **10 ecological zones** implemented in **Godot Engine 4.7.2**.

---

<a id="en-architecture"></a>

## Computational Architecture

<a id="en-core"></a>

### Neurochemical Core and Plutchik Mapping

Each agent's continuous affective state is represented by the normalized monoaminergic vector $\vec{NT}(t) = [DA(t),\; 5\text{-HT}(t),\; NA(t)]^T \in [0, 1]^3$, anchored at the homeostatic center $\vec{\beta}_{\text{base}} = [0.50;\; 0.50;\; 0.50]^T$ with asymmetric baseline gains ($\alpha_{DA} = 0.25$, $\alpha_{5\text{-HT}} = 0.15$, and $\alpha_{NA} = 0.35$).

Internal dynamics integrate:
- **Individual Behavioral DNA (10 parameters):** five OCEAN personality traits, two Hofstede cultural dimensions, biological sex reactivity multiplier ($M_{\text{sex}}$), metabolic hunger multiplier ($M_{\text{fome}} \in [0.80;\; 1.20]$), and individual sleep-pressure threshold ($\theta_{\text{sono}} \in [0.15;\; 0.50]$).
- **Bounded modulation and edge damping:** combined seven-layer shift capped at $c_{\max} = \pm 0.15$ and progressive boundary damping $F_{\text{borda}}$ near $0.0$ and $1.0$, preventing artificial saturation at the cube's vertices.
- **Affective inertia and phasic events:** slower homeostatic return than activation ($p_{\text{rec}} = 0.25$ awake; $0.60$ sleeping), stochastic emotional shocks, depressive rumination, emotional contagion, and defensive motor freezing (*Panic Freeze* and *Orienting Freeze*).
- **Volumetric radial classification (25 states):** based on the Euclidean distance $d(t)$ from the neutral center, agents map to **Homeostasis** ($d < 0.16$) or to one of Plutchik's eight primary families across three intensity shells — **Mild** ($d \in [0.16;\; 0.53]$), **Medium** ($d \in (0.53;\; 0.70]$), and **Intense** ($d > 0.70$) — empirically preserving Plutchik's conical intensity hierarchy.

<a id="en-layers"></a>

### The Seven Modulatory Layers (C1–C7)

| Layer | Type | Module | Functional Role |
| :--- | :--- | :--- | :--- |
| **C1** | Intrinsic | **Primary Biological Drives** | Hunger, Energy/Sleep (two-process circadian regulation), Social, and Safety with hierarchical precedence ($k_{\text{seg}} > k_{\text{ener}} > k_{\text{fome}} > k_{\text{soc}}$) and organic vitality $V(t) \in [0, 1]$. |
| **C2** | Intrinsic | **OCEAN Personality** | Openness ($O$), Conscientiousness ($C$), Extraversion ($E$), Agreeableness ($A$), and Neuroticism ($N$) acting as continuous dispositional filters across all contexts. |
| **C3** | Contextual | **Hofstede Cultural Dimensions** | Uncertainty Avoidance ($UAI$) and Collectivism ($COL$), modulating risk appraisal, ambiguity intolerance, cooperation, and hedonic cost of isolation. |
| **C4** | Contextual | **Climate and Photoperiod** | Ambient temperature ($T_{\text{amb}}$), solar luminosity ($L$), and relative humidity ($U$) coupled to a 24-hour circadian clock ($1{,}200\text{ s}$ simulated) with stochastic cloud cover and rainfall. |
| **C5** | Contextual | **Local Environmental Stressors** | Crowding noise ($R_{\text{local}}$), dynamic sector pollution on a $5 \times 4$ spatial grid ($P_{\text{setor}}$), and imminent physical threat ($A_{\text{iminente}}$). |
| **C6** | Intrinsic | **Biological Sex** | Sympatho-adrenergic reactivity multiplier ($M_{\text{sex}} \in \{1.0;\; 1.1\}$) acting selectively on the noradrenergic ($NA$) axis. |
| **C7** | Contextual | **Directional Pairwise Social Affinity** | Asymmetric pairwise matrix ($A_{ij} \in [-1, +1]$) initialized via psychological/cultural homophily, with boundary-damped contextual updates, passive cooling ($\gamma_{\text{aff}} = 0.00018\text{ s}^{-1}$), and emotional contagion. |

<a id="en-zones"></a>

### The Ten Ecological Zones

The continuous 2D ecosystem ($1{,}920 \times 1{,}080\text{ px}$, populated by $N_{\text{ag}} = 12$ autonomous agents) periodically spawns ten ecological stimulus-action zones:

| ID | Ecological Zone | Base Plutchik Family | Target Vector $(DA;\; 5\text{-HT};\; NA)$ | Capacity | Nominal Duration |
| :-: | :--- | :--- | :---: | :-: | :-: |
| 1 | **Nutrition** (`NUTRITION`) | Joy | $[0.85;\; 0.80;\; 0.20]$ | 1–2 | 25.0 s |
| 2 | **Safety Haven** (`SAFETY_HAVEN`) | Trust | $[0.20;\; 0.90;\; 0.10]$ | 1–2 | 45.0 s |
| 3 | **Fear Alarm** (`FEAR_ALARM`) | Fear | $[0.80;\; 0.15;\; 0.20]$ | 1–2 | 15.0 s |
| 4 | **Exploration** (`EXPLORATION`) | Surprise | $[0.85;\; 0.85;\; 0.80]$ | 1–2 | 20.0 s |
| 5 | **Deprivation** (`DEPRIVATION`) | Sadness | $[0.15;\; 0.10;\; 0.20]$ | 1–2 | 30.0 s |
| 6 | **Repulsion** (`REPULSION`) | Disgust | $[0.20;\; 0.80;\; 0.85]$ | 1–2 | 20.0 s |
| 7 | **Obstacle** (`OBSTACLE`) | Anger | $[0.85;\; 0.15;\; 0.85]$ | 1–2 | 30.0 s |
| 8 | **Vigilance** (`EXPECTATION`) | Anticipation | $[0.15;\; 0.15;\; 0.90]$ | 1 (+ perimeter) | 30.0 s |
| 9 | **Social Gathering** (`SOCIAL_NEUTRAL`) | Central Regulation (Mixed) | $[0.62;\; 0.68;\; 0.38]$ | 2–6 | 75.0 s |
| 10 | **Sleep & Rest** (`SLEEP_REST`) | Physiological / Circadian | $[0.20;\; 0.70;\; 0.10]$ | 1 | 15.0–480.0 s |

---

<a id="en-validation"></a>

## Experimental Validation Protocol

The architecture was evaluated across **800 independent simulation runs** (**9,600 simulated agents**) structured in three complementary stages (240 Hz physics tick rate and headless $500\times$ time acceleration):

1. **Stage 1 — Full Factorial Ablation ($2^7$):** all $2^7 = 128$ binary layer combinations $\times 5$ random seeds $= \mathbf{640\text{ runs}}$ ($7{,}680$ agents; $2{,}296{,}320$ records collected from Day 5 to Day 10 at $\Delta t_{\text{log}} = 20\text{ s}$ after a 4-day warm-up). Analyzed via **$2^7$ factorial ANOVA** (7 main effects + 21 second-order interactions, $\text{df}_{\text{error}} = 611$, partial eta-squared $\eta_p^2$) and **42 pairwise Welch's $t$-tests** (Cohen's $d$).
2. **Stage 2 — Local Parameter Sensitivity Analysis (OFAT $\pm 20\%$):** one-factor-at-a-time $-20\%$ and $+20\%$ perturbations across six core coefficients ($k_{\text{fome,decay}}$, $k_{\text{ener,decay}}$, $k_{\text{seg,decay}}$, $k_{\text{soc,decay}}$, $c_{\max}$, and $\gamma_{\text{aff}}$), totaling 13 conditions $\times 10$ seeds $= \mathbf{130\text{ runs}}$ ($1{,}560$ agents), evaluated through **36 Welch's $t$-tests** against the calibrated baseline.
3. **Stage 3 — Long-Horizon Longitudinal Validation (100 Days):** $\mathbf{30\text{ runs}}$ of the full model (`Config_ID = 127`) over 100 continuous simulated days ($360$ agents; $426{,}216$ consolidated records at $\Delta t_{\text{log}} = 100\text{ s}$) to verify neurochemical, physiological, and social stationarity.

---

<a id="en-results"></a>

## Main Empirical Results

### Full Model Performance (`Config_ID = 127`, `1111111`)

| Metric | 10-Day Horizon (Stage 1) | 100-Day Horizon (Stage 3) |
| :--- | :---: | :---: |
| **Runs / Agents** | 5 runs (60 agents) | 30 runs (360 agents) |
| **Final Survival Rate** | **95.0% ± 4.6%** (57/60) | **51.67%** (186/360) |
| **Emotional State Coverage** | **25 / 25** | **25 / 25** |
| **Extended Shannon Entropy ($H_{\text{est}}$, live sample)** | **4.158 bits** (0.895 norm.) | **4.259 bits** (0.917 norm.) |
| **Normalized Primary Entropy ($H_{\text{prim,norm}}$)** | **0.893** | **0.937** |
| **Conical Hierarchy (Mild / Medium / Intense / Homeostasis)** | 50.7% / 32.0% / 15.5% / 1.8% | 54.7% / 32.07% / 11.43% / 1.8% |
| **Mean Neurotransmitters ($DA$ / $5\text{-HT}$ / $NA$)** | 0.460 / 0.397 / 0.590 | **0.496 / 0.485 / 0.503** |
| **Boundary Saturation ($\le 0.01$ or $\ge 0.99$)** | $< 10\%$ across all axes | 8.1% ($DA$) / 4.8% ($5\text{-HT}$) / 5.6% ($NA$) |
| **Social Network (Allies / Neutral / Rivals)** | 55.3% / 11.4% / 33.3% | 49.7% / 26.3% / 23.9% |
| **Mean Relational Asymmetry ($\lvert A_{ij} - A_{ji} \rvert$)** | **0.473** (extreme sat.: 8.9%) | **0.654** (extreme sat.: 31.4%) |

### Summary of Statistical Evidence

- **Non-Redundancy of All 7 Layers ($2^7$ ANOVA, $N = 640$):** every layer yields statistically significant ($p < 0.05$) and functionally distinct contributions:
  - **C1 (Drives):** governs survival ($\eta_p^2 = 0.9980$), drive transitions ($\eta_p^2 = 0.9962$), state coverage ($\eta_p^2 = 0.6323$), and social network viability ($\eta_p^2 = 0.9041$).
  - **C7 (Social Affinity):** drives social polarization ($\eta_p^2 = 0.9856$) and introduces realistic conflict costs on survival ($\eta_p^2 = 0.0339$, $p < 0.0001$).
  - **C2 (OCEAN):** moderates social hyper-polarization ($\eta_p^2 = 0.5474$) while expanding state coverage ($\eta_p^2 = 0.1887$) and extended entropy ($\eta_p^2 = 0.1347$).
  - **C3 (Hofstede):** significantly modulates social polarization ($\eta_p^2 = 0.0589$, $p < 0.0001$) and survival ($p = 0.0434$).
  - **C5 (Environmental Stressors):** shifts affective distribution toward aversive and alert states, impacting primary entropy ($p = 0.0025$), extended entropy ($p = 0.0126$), and active states ($p = 0.0169$).
  - **C6 (Biological Sex):** selectively increases extended entropy ($p = 0.0396$) and drive transitions ($p = 0.0087$) without distorting social polarization or survival.
  - **C4 (Climate):** operates via a significant second-order interaction with primary drives on extended entropy ($C_1 \times C_4$: $p = 0.0432$) and increases safety-seeking behavior under circadian and weather cycles.
- **Parametric Robustness ($\pm 20\%$ Sensitivity):** statistical stability confirmed in **34 out of 36 Welch's $t$-tests (94.4%, $p > 0.05$)**. The only significant shifts occurred in survival when accelerating baseline hunger rate ($p = 0.032$) or safety decay ($p = 0.019$) by $+20\%$, while emotional diversity and social polarization remained statistically invariant.

---

<a id="en-structure"></a>

## Repository Structure

```text
A-Arquitetura-da-Emocao-em-NPCs/
├── src/                                  # Godot Engine 4.7.2 project
│   ├── project.godot                     # Main Godot project configuration
│   ├── scenes/
│   │   ├── simulation_world.tscn         # Main multi-agent ecosystem scene
│   │   ├── npc.tscn                      # Autonomous agent scene
│   │   └── stimulus_zone.tscn            # Ecological stimulus zone scene
│   ├── scripts/
│   │   ├── npc.gd                        # Neurochemical core, 7 layers, Plutchik & decisions
│   │   ├── simulation_world.gd           # Circadian clock, climate, pollution grid & spawning
│   │   ├── stimulus_zone.gd              # Contextual rules for the 10 zones & phasic shocks
│   │   ├── GlobalSettings.gd             # Global parameters, C1–C7 toggles & headless mode
│   │   └── DataCollector.gd              # High-frequency temporal CSV logging module
│   └── images/                           # Sprites and icons for visual inspection UI
├── results/                              # Consolidated CSV datasets and reference plots
├── unificar_logs.py                      # Aggregates raw CSV logs from experimental batches
├── analise_ablacao_anova.py              # 2^7 factorial ANOVA, partial eta^2 & heatmap
├── analise_pairwise.py                   # Pairwise Welch's t-tests and Cohen's d analysis
├── analise_sensibilidade.py              # OFAT (±20%) sensitivity and stability validation
├── analise_dataset_unificado.py          # Aggregated 10-day and 100-day metrics
├── analise_emotions.py                   # Shannon entropy, coverage & conical hierarchy
├── analise_needs.py                      # Physiological needs trajectories & Gaussian bands
├── Relatório de Projeto Final 2 Felipe de Aragão Falcão 2120360.pdf
├── LICENSE
└── README.md
```

---

<a id="en-how-to-run"></a>

## How to Run

### 1. Clone the repository

```bash
git clone [https://github.com/Rekaniry/A-Arquitetura-da-Emocao-em-NPCs.git](https://github.com/Rekaniry/A-Arquitetura-da-Emocao-em-NPCs.git)
cd A-Arquitetura-da-Emocao-em-NPCs
```

### 2. Run the simulation in Godot Engine 4.7.2

1. Open **Godot Engine 4.7.2**.
2. Click **Import** and select `src/project.godot`.
3. Run the main scene (`src/scenes/simulation_world.tscn`) for interactive visual inspection ($50\times$), or configure experimental batches, layer switches ($C_1$–$C_7$), and headless mode (`no_render_training = true`, $500\times$) in `src/scripts/GlobalSettings.gd`.

### 3. Run the statistical analysis scripts (Python 3)

Install the required dependencies:

```bash
pip install numpy pandas scipy matplotlib seaborn
```

Run the analysis scripts from the repository root:

```bash
python unificar_logs.py
python analise_ablacao_anova.py
python analise_pairwise.py
python analise_sensibilidade.py
python analise_dataset_unificado.py
python analise_emotions.py
python analise_needs.py
```

---

<a id="en-report"></a>

## Full Thesis Report

The complete mathematical formalization (Equations 1–216), parametric matrices for all ten ecological zones, all 128 factorial ablation rows, and detailed discussion of hypotheses $H_1$–$H_5$ are available in the full report included in this repository (in Portuguese, with English Abstract):

- [`Relatório de Projeto Final 2 Felipe de Aragão Falcão 2120360.pdf`](Relat%C3%B3rio%20de%20Projeto%20Final%202%20Felipe%20de%20Arag%C3%A3o%20Falc%C3%A3o%202120360.pdf) *(164 pages)*

---

<a id="en-citation"></a>

## Citation

If you use this codebase, mathematical formulation, or experimental protocol in your research, please cite:

```bibtex
@thesis{falcao2026architecture,
  author      = {Falcão, Felipe de Aragão},
  title       = {A Arquitetura da Emoção em NPCs: Um Modelo Neuroquímico de Sete Camadas Integrando Impulsos Biológicos, Personalidade, Sexo Biológico, Cultura, Clima, Estresse Ambiental e Afinidade Social Validado por Ablação Fatorial, Sensibilidade Paramétrica e Análise Longitudinal},
  school      = {Pontifical Catholic University of Rio de Janeiro (PUC-Rio)},
  department  = {Department of Informatics},
  type        = {Undergraduate Senior Thesis (Final Project II)},
  address     = {Rio de Janeiro, RJ, Brazil},
  year        = {2026},
  month       = {December},
  url         = {[https://github.com/Rekaniry/A-Arquitetura-da-Emocao-em-NPCs](https://github.com/Rekaniry/A-Arquitetura-da-Emocao-em-NPCs)}
}
```

---

<a id="en-license"></a>

## License

This project is distributed under the terms provided in the [`LICENSE`](LICENSE) file.