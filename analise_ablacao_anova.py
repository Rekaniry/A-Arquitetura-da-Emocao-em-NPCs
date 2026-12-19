import math
import os
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd
import seaborn as sns

# --- Funções Estatísticas Exatas em Python Puro (sem dependência de scipy) ---
def _betacf(a: float, b: float, x: float) -> float:
  max_iter = 200
  eps = 3.0e-14
  fpmin = 1.0e-300
  qab = a + b
  qap = a + 1.0
  qam = a - 1.0
  c = 1.0
  d = 1.0 - qab * x / qap
  if abs(d) < fpmin:
    d = fpmin
  d = 1.0 / d
  h = d
  for m in range(1, max_iter + 1):
    m2 = 2 * m
    aa = m * (b - m) * x / ((qam + m2) * (a + m2))
    d = 1.0 + aa * d
    if abs(d) < fpmin:
      d = fpmin
    c = 1.0 + aa / c
    if abs(c) < fpmin:
      c = fpmin
    d = 1.0 / d
    h *= d * c
    aa = -(a + m) * (qab + m) * x / ((a + m2) * (qap + m2))
    d = 1.0 + aa * d
    if abs(d) < fpmin:
      d = fpmin
    c = 1.0 + aa / c
    if abs(c) < fpmin:
      c = fpmin
    d = 1.0 / d
    delta = d * c
    h *= delta
    if abs(delta - 1.0) < eps:
      break
  return h

def betainc(a: float, b: float, x: float) -> float:
  if x <= 0.0:
    return 0.0
  if x >= 1.0:
    return 1.0
  bt = math.exp(
      math.lgamma(a + b) - math.lgamma(a) - math.lgamma(b)
      + a * math.log(x) + b * math.log(1.0 - x)
  )
  if x < (a + 1.0) / (a + b + 2.0):
    return bt * _betacf(a, b, x) / a
  return 1.0 - bt * _betacf(b, a, 1.0 - x) / b

def f_pvalue(f_val: float, df1: float, df2: float) -> float:
  if f_val <= 0.0 or np.isnan(f_val):
    return 1.0
  x = df2 / (df2 + df1 * f_val)
  return betainc(df2 / 2.0, df1 / 2.0, x)

def welch_ttest(a: np.ndarray, b: np.ndarray):
  a = np.asarray(a, dtype=float)
  b = np.asarray(b, dtype=float)
  n1, n2 = len(a), len(b)
  m1, m2 = np.mean(a), np.mean(b)
  v1, v2 = np.var(a, ddof=1), np.var(b, ddof=1)
  se1, se2 = v1 / n1, v2 / n2
  se_sum = se1 + se2
  if se_sum <= 1e-18:
    return 0.0, 1.0
  t_stat = (m1 - m2) / math.sqrt(se_sum)
  df = (se_sum ** 2) / ((se1 ** 2) / (n1 - 1) + (se2 ** 2) / (n2 - 1))
  x = df / (df + t_stat ** 2)
  p_val = betainc(df / 2.0, 0.5, x)
  return t_stat, p_val

# --- Configuração e Leitura do Dataset Mestre ---
user_appdata = os.path.expanduser("~")
log_dir = os.path.join(
    user_appdata, "AppData", "Roaming", "Godot", "app_userdata", "Iniciação Científica"
)
dataset_path = os.path.join(log_dir, "DATASET_MESTRE_TCC.csv")

print(f"Carregando dataset mestre para ANOVA Fatorial 2^7 de: {dataset_path}")
if not os.path.exists(dataset_path):
  raise FileNotFoundError(f"Dataset não encontrado em: {dataset_path}")

factor_cols = [
    "Enable_Drives",
    "Enable_OCEAN",
    "Enable_Hofstede",
    "Enable_Climate",
    "Enable_EnvironmentalStress",
    "Enable_BiologicalSex",
    "Enable_SocialAffinity",
]
factor_short = {
    "Enable_Drives": "C1:Drives",
    "Enable_OCEAN": "C2:OCEAN",
    "Enable_Hofstede": "C3:Hofstede",
    "Enable_Climate": "C4:Climate",
    "Enable_EnvironmentalStress": "C5:EnvStress",
    "Enable_BiologicalSex": "C6:BioSex",
    "Enable_SocialAffinity": "C7:SocialAff",
}

PRIMARY_FAMILY_MAP = {
    "Ecstasy": "Joy", "Joy": "Joy", "Serenity": "Joy",
    "Admiration": "Trust", "Trust": "Trust", "Acceptance": "Trust",
    "Loathing": "Disgust", "Disgust": "Disgust", "Boredom": "Disgust",
    "Amazement": "Surprise", "Surprise": "Surprise", "Distraction": "Surprise",
    "Grief": "Sadness", "Sadness": "Sadness", "Pensiveness": "Sadness",
    "Terror": "Fear", "Fear": "Fear", "Apprehension": "Fear",
    "Rage": "Anger", "Anger": "Anger", "Annoyance": "Anger",
    "Vigilance": "Anticipation", "Anticipation": "Anticipation", "Interest": "Anticipation",
    "Homeostasis": "Neutral",
}
PRIMARY_FAMILIES = ["Joy", "Trust", "Fear", "Surprise", "Sadness", "Disgust", "Anger", "Anticipation", "Neutral"]

aff_cols = [f"Aff_{j}" for j in range(12)]
use_cols = [
    "Run_ID", "NPC_ID", "Day", "Hour", "Minute",
    "DA", "5HT", "NA", "VIT", "Emotion", "Drive", "Is_Dead"
] + factor_cols + aff_cols

run_records = []
family_dist_records = []
chunk_size = 250_000
tail_buffer = pd.DataFrame()

print("Processando 2,29M linhas em blocos...")
for chunk in pd.read_csv(dataset_path, usecols=use_cols, chunksize=chunk_size):
  combined = pd.concat([tail_buffer, chunk], ignore_index=True)
  last_run = combined["Run_ID"].iloc[-1]
  if last_run < 639:
    tail_buffer = combined[combined["Run_ID"] == last_run].copy()
    proc_df = combined[combined["Run_ID"] < last_run]
  else:
    tail_buffer = pd.DataFrame()
    proc_df = combined

  for run_id, r_grp in proc_df.groupby("Run_ID"):
    flags = {f: int(bool(r_grp[f].iloc[0])) for f in factor_cols}
    config_id = int(run_id) % 128

    # 1. Sobrevivência e Vitalidade Final (Robustez Homeostática)
    last_npc = r_grp.groupby("NPC_ID").last().reset_index()
    survival_rate = (1.0 - last_npc["Is_Dead"].mean()) * 100.0
    mean_vit_final = float(last_npc["VIT"].mean())

    # 2. Métricas Emocionais (Estendidas + Primárias de Plutchik) e Neuroquímicas
    alive = r_grp[r_grp["Is_Dead"] == 0]
    living_emos = alive[alive["Emotion"] != "Dead"]["Emotion"]
    if len(living_emos) > 0:
      probs_ext = living_emos.value_counts(normalize=True).values
      shannon_ext = float(-np.sum(probs_ext * np.log2(probs_ext + 1e-12)))
      shannon_ext_norm = shannon_ext / np.log2(25.0)
      active_states = int(living_emos.nunique())

      living_prim = living_emos.map(PRIMARY_FAMILY_MAP).fillna("Neutral")
      prim_vc = living_prim.value_counts(normalize=True)
      probs_prim = prim_vc.values
      shannon_prim_norm = float(-np.sum(probs_prim * np.log2(probs_prim + 1e-12)) / np.log2(9.0))
      fam_shares = {fam: float(prim_vc.get(fam, 0.0) * 100.0) for fam in PRIMARY_FAMILIES}
    else:
      shannon_ext = 0.0
      shannon_ext_norm = 0.0
      active_states = 0
      shannon_prim_norm = 0.0
      fam_shares = {fam: 0.0 for fam in PRIMARY_FAMILIES}

    fam_row = {"Run_ID": int(run_id), "Config_ID": config_id}
    fam_row.update(fam_shares)
    family_dist_records.append(fam_row)

    nt_disp = float((alive["DA"].std() + alive["5HT"].std() + alive["NA"].std()) / 3.0) if len(alive) > 1 else 0.0

    # 3. Distribuição Comportamental (Drives) e Transições de Estado
    if len(alive) > 0:
      drv_vc = alive["Drive"].value_counts(normalize=True)
      pct_idle = float(drv_vc.get("idle", 0.0) * 100.0)
      pct_hunger = float(drv_vc.get("hunger", 0.0) * 100.0)
      pct_energy = float(drv_vc.get("energy", 0.0) * 100.0)
      pct_social = float(drv_vc.get("social", 0.0) * 100.0)
      pct_safety = float(drv_vc.get("safety", 0.0) * 100.0)
    else:
      pct_idle = pct_hunger = pct_energy = pct_social = pct_safety = 0.0

    drive_changes_list = []
    emo_changes_list = []
    for _, npc_grp in r_grp.groupby("NPC_ID"):
      alive_npc = npc_grp[npc_grp["Is_Dead"] == 0]
      if len(alive_npc) > 1:
        d_vals = alive_npc["Drive"].values
        e_vals = alive_npc["Emotion"].values
        drive_changes_list.append(int((d_vals[1:] != d_vals[:-1]).sum()))
        emo_changes_list.append(int((e_vals[1:] != e_vals[:-1]).sum()))
    mean_drive_changes = float(np.mean(drive_changes_list)) if drive_changes_list else 0.0
    mean_emo_changes = float(np.mean(emo_changes_list)) if emo_changes_list else 0.0

    # 4. Métricas Sociais Pairwise no instante final do Run
    if len(last_npc) == 12:
      mat = last_npc.sort_values("NPC_ID")[aff_cols].values
      mask = ~np.eye(12, dtype=bool)
      mean_abs_aff = float(np.mean(np.abs(mat[mask])))
      mean_asym_aff = float(np.mean(np.abs(mat - mat.T)[mask]))
    else:
      mean_abs_aff = 0.0
      mean_asym_aff = 0.0

    rec = {
        "Run_ID": int(run_id),
        "Config_ID": config_id,
        "Survival_Rate": survival_rate,
        "VIT_Final": mean_vit_final,
        "Shannon_Entropy": shannon_ext,
        "Ext_Entropy_Norm": shannon_ext_norm,
        "Prim_Entropy_Norm": shannon_prim_norm,
        "Active_States": active_states,
        "NT_Dispersion": nt_disp,
        "Drive_Changes": mean_drive_changes,
        "Emotion_Changes": mean_emo_changes,
        "Pct_Idle": pct_idle,
        "Pct_Hunger": pct_hunger,
        "Pct_Energy": pct_energy,
        "Pct_Social": pct_social,
        "Pct_Safety": pct_safety,
        "Social_Polarization": mean_abs_aff,
        "Social_Asymmetry": mean_asym_aff,
    }
    rec.update(flags)
    run_records.append(rec)

df_runs = pd.DataFrame(run_records).sort_values("Run_ID").reset_index(drop=True)
df_fam = pd.DataFrame(family_dist_records)
summary_csv = os.path.join(log_dir, "RESUMO_640_RUNS_FATORIAL.csv")
df_runs.to_csv(summary_csv, index=False)
print(f"Resumo consolidado dos {len(df_runs)} runs salvo em: {summary_csv}")

# --- 1. ANOVA FATORIAL COMPLETA 2^7 (Efeitos Principais + Interações de 2ª Ordem) ---
def run_factorial_anova_2k(df_data: pd.DataFrame, dv: str) -> pd.DataFrame:
  y = df_data[dv].values
  n_total = len(y)
  ss_total = np.sum((y - np.mean(y)) ** 2)

  X_main = {factor_short[f]: np.where(df_data[f].values == 1, 1.0, -1.0) for f in factor_cols}
  terms = [(name, "Principal", vec) for name, vec in X_main.items()]

  f_names = list(X_main.keys())
  for i in range(len(f_names)):
    for j in range(i + 1, len(f_names)):
      inter_name = f"{f_names[i]} x {f_names[j]}"
      terms.append((inter_name, "Interação 2ª", X_main[f_names[i]] * X_main[f_names[j]]))

  ss_explained = 0.0
  rows = []
  for term_name, term_type, vec in terms:
    contrast = np.sum(vec * y)
    ss_term = (contrast ** 2) / n_total
    ss_explained += ss_term
    mean_on = np.mean(y[vec > 0])
    mean_off = np.mean(y[vec < 0])
    rows.append({
        "Termo": term_name,
        "Tipo": term_type,
        "Mean_OFF": mean_off,
        "Mean_ON": mean_on,
        "Delta_ON_OFF": mean_on - mean_off,
        "SS": ss_term,
    })

  df_error = n_total - 1 - len(terms)
  ss_error = max(ss_total - ss_explained, 1e-12)
  ms_error = ss_error / df_error

  res_df = pd.DataFrame(rows)
  res_df["F"] = res_df["SS"] / ms_error
  res_df["p_value"] = res_df["F"].apply(lambda f_v: f_pvalue(f_v, 1.0, float(df_error)))
  res_df["Partial_Eta2"] = res_df["SS"] / (res_df["SS"] + ss_error)
  res_df["Signif"] = res_df["p_value"].apply(
      lambda p: "***" if p < 0.001 else ("**" if p < 0.01 else ("*" if p < 0.05 else "ns"))
  )
  return res_df

metrics_to_analyze = [
    ("Survival_Rate", "Robustez Homeostática / Sobrevivência (%)"),
    ("Prim_Entropy_Norm", "Entropia Primária Normalizada (8 Famílias Plutchik)"),
    ("Shannon_Entropy", "Entropia Emocional Estendida (bits)"),
    ("Active_States", "Cobertura de Estados Estendidos (de 25)"),
    ("Drive_Changes", "Transições Comportamentais por NPC (State Changes)"),
    ("Social_Polarization", "Polarização Social Média |A_ij|"),
]

all_anova_tables = []
for col_dv, label_dv in metrics_to_analyze:
  anova_tbl = run_factorial_anova_2k(df_runs, col_dv)
  anova_tbl.insert(0, "Metrica", col_dv)
  all_anova_tables.append(anova_tbl)

  print(f"\n==========================================================================")
  print(f"ANOVA FATORIAL 2^7 -> {label_dv}")
  print(f"==========================================================================")
  main_sub = anova_tbl[anova_tbl["Tipo"] == "Principal"][
      ["Termo", "Mean_OFF", "Mean_ON", "Delta_ON_OFF", "F", "p_value", "Partial_Eta2", "Signif"]
  ]
  print(main_sub.to_string(index=False, float_format=lambda x: f"{x:.4f}"))

  sig_inter = anova_tbl[(anova_tbl["Tipo"] == "Interação 2ª") & (anova_tbl["p_value"] < 0.05)].sort_values("F", ascending=False)
  print(f"\n--- Top Interações de 2ª Ordem Significativas (p < 0.05): {len(sig_inter)} de 21 ---")
  if not sig_inter.empty:
    print(sig_inter[["Termo", "Delta_ON_OFF", "F", "p_value", "Partial_Eta2", "Signif"]].head(6).to_string(index=False, float_format=lambda x: f"{x:.4f}"))

full_anova_df = pd.concat(all_anova_tables, ignore_index=True)
full_anova_df.to_csv(os.path.join(log_dir, "TABELA_ANOVA_2_7_COMPLETA.csv"), index=False)

# --- 2. COMPARAÇÃO DOS 7 MODULADORES ISOLADOS SOBRE DRIVES vs. MODELO COMPLETO ---
isolated_configs = [
    (0, "C0: Nulo (Sem Camadas)"),
    (1, "C1: Baseline Core Drives"),
    (3, "C1+C2: Drives + OCEAN"),
    (5, "C1+C3: Drives + Hofstede"),
    (9, "C1+C4: Drives + Climate"),
    (17, "C1+C5: Drives + EnvStress"),
    (33, "C1+C6: Drives + BioSex"),
    (65, "C1+C7: Drives + SocialAff"),
    (127, "C1..C7: Modelo Completo"),
]

def build_comparison_table(config_list):
  rows = []
  for cid, cname in config_list:
    sub = df_runs[df_runs["Config_ID"] == cid]
    rows.append({
        "Config_ID": cid,
        "Arquitetura": cname,
        "Sobrev_%": f"{sub['Survival_Rate'].mean():.1f}±{sub['Survival_Rate'].std():.1f}",
        "Prim_Ent": f"{sub['Prim_Entropy_Norm'].mean():.3f}±{sub['Prim_Entropy_Norm'].std():.3f}",
        "Ext_Ent_bits": f"{sub['Shannon_Entropy'].mean():.2f}±{sub['Shannon_Entropy'].std():.2f}",
        "Estados_Unicos": f"{sub['Active_States'].mean():.1f}±{sub['Active_States'].std():.1f}",
        "Trocas_Drive": f"{sub['Drive_Changes'].mean():.1f}",
        "Idle_%": f"{sub['Pct_Idle'].mean():.1f}",
        "Hunger_%": f"{sub['Pct_Hunger'].mean():.1f}",
        "Energy_%": f"{sub['Pct_Energy'].mean():.1f}",
        "Social_%": f"{sub['Pct_Social'].mean():.1f}",
        "Safety_%": f"{sub['Pct_Safety'].mean():.1f}",
        "Social_Pol": f"{sub['Social_Polarization'].mean():.3f}",
    })
  return pd.DataFrame(rows)

df_iso_print = build_comparison_table(isolated_configs)
df_iso_print.to_csv(os.path.join(log_dir, "TABELA_MODULADORES_ISOLADOS_VS_COMPLETO.csv"), index=False)

print("\n==========================================================================")
print("COMPARAÇÃO: 7 MODULADORES ISOLADOS SOBRE DRIVES vs. MODELO COMPLETO (ID 127)")
print("==========================================================================")
print(df_iso_print.to_string(index=False))

# --- 3. TESTES t DE WELCH + COHEN'S d (Cada Camada Isolada vs. Modelo Completo ID 127) ---
full_runs = df_runs[df_runs["Config_ID"] == 127]
welch_rows = []
print("\n--- Testes t de Welch: Variantes Isoladas (IDs 1, 3, 5, 9, 17, 33, 65) vs. Modelo Completo (ID 127) ---")
for cid, cname in isolated_configs[1:-1]:
  sub = df_runs[df_runs["Config_ID"] == cid]
  print(f"\n[Comparação: {cname} (ID {cid}) vs. Modelo Completo (ID 127)]")
  for m_col, m_lbl in [
      ("Survival_Rate", "Sobrevivência (%)"),
      ("Prim_Entropy_Norm", "Entropia Primária Norm."),
      ("Shannon_Entropy", "Entropia Estendida (bits)"),
      ("Active_States", "Estados Únicos (de 25)"),
      ("Drive_Changes", "Transições Comportamentais"),
      ("Social_Polarization", "Polarização Social |A_ij|"),
  ]:
    t_stat, p_val = welch_ttest(full_runs[m_col].values, sub[m_col].values)
    pooled_sd = np.sqrt((full_runs[m_col].std()**2 + sub[m_col].std()**2) / 2.0)
    cohen_d = (full_runs[m_col].mean() - sub[m_col].mean()) / max(pooled_sd, 1e-9)
    sig = "***" if p_val < 0.001 else ("**" if p_val < 0.01 else ("*" if p_val < 0.05 else "ns"))
    welch_rows.append({
        "Comparacao": f"{cname} vs Completo",
        "Metrica": m_col,
        "Mean_Isolada": sub[m_col].mean(),
        "Mean_Completo": full_runs[m_col].mean(),
        "t_Welch": t_stat,
        "p_value": p_val,
        "Cohen_d": cohen_d,
        "Signif": sig,
    })
    print(f"  {m_lbl:28s}: {sub[m_col].mean():6.3f} vs {full_runs[m_col].mean():6.3f} | t={t_stat:+7.3f}, p={p_val:.4f} ({sig}), d={cohen_d:+.2f}")

pd.DataFrame(welch_rows).to_csv(os.path.join(log_dir, "TABELA_WELCH_T_TESTS.csv"), index=False)

# --- 4. RANKING DAS 128 CONFIGURAÇÕES ---
cfg_agg = df_runs.groupby("Config_ID").agg({
    "Survival_Rate": ["mean", "std"],
    "Prim_Entropy_Norm": ["mean", "std"],
    "Shannon_Entropy": ["mean", "std"],
    "Active_States": ["mean", "std"],
    "Social_Polarization": ["mean", "std"],
}).reset_index()
cfg_agg.columns = ["_".join(c).strip("_") for c in cfg_agg.columns]
cfg_agg.to_csv(os.path.join(log_dir, "RANKING_128_CONFIGURACOES.csv"), index=False)

print("\n--- Top 5 Configurações em Entropia Estendida (dentre todas as 128) ---")
print(cfg_agg.sort_values("Shannon_Entropy_mean", ascending=False).head(5)[
    ["Config_ID", "Survival_Rate_mean", "Prim_Entropy_Norm_mean", "Shannon_Entropy_mean", "Active_States_mean", "Social_Polarization_mean"]
].to_string(index=False, float_format=lambda x: f"{x:.3f}"))

print("\n--- Top 5 Configurações em Sobrevivência (dentre todas as 128) ---")
print(cfg_agg.sort_values("Survival_Rate_mean", ascending=False).head(5)[
    ["Config_ID", "Survival_Rate_mean", "Prim_Entropy_Norm_mean", "Shannon_Entropy_mean", "Active_States_mean", "Social_Polarization_mean"]
].to_string(index=False, float_format=lambda x: f"{x:.3f}"))

# --- 5. GERAÇÃO DOS GRÁFICOS (300 DPI) ---
sns.set_theme(style="whitegrid")

# Figura 1: Heatmap de Tamanho de Efeito (Partial Eta^2)
pivot_eta = full_anova_df[full_anova_df["Tipo"] == "Principal"].pivot(
    index="Termo", columns="Metrica", values="Partial_Eta2"
)
plt.figure(figsize=(12, 6))
sns.heatmap(pivot_eta, annot=True, fmt=".3f", cmap="YlGnBu", cbar_kws={"label": "Tamanho de Efeito (η² parcial)"})
plt.title("Impacto Estatístico de Cada Camada Moduladora (ANOVA Fatorial 2⁷ | N = 640 Runs)", fontsize=12.5, fontweight="bold")
plt.xlabel("Métrica de Avaliação Arquitetural", fontsize=11)
plt.ylabel("Camada Moduladora", fontsize=11)
plt.tight_layout()
plt.savefig(os.path.join(log_dir, "anova_heatmap_tamanho_efeito.png"), dpi=300)
plt.close()

# Figura 2: Distribuição Empilhada das Famílias Primárias de Plutchik (Moduladores Isolados vs. Completo)
iso_ids = [c[0] for c in isolated_configs]
iso_labels = [c[1] for c in isolated_configs]
fam_sub = df_fam[df_fam["Config_ID"].isin(iso_ids)].groupby("Config_ID")[PRIMARY_FAMILIES].mean().loc[iso_ids]

fam_colors = {
    "Joy": "#FFD700", "Trust": "#7CFC00", "Fear": "#9370DB",
    "Surprise": "#00CED1", "Sadness": "#4169E1", "Disgust": "#556B2F",
    "Anger": "#DC143C", "Anticipation": "#FF8C00", "Neutral": "#A9A9A9",
}
ax = fam_sub.plot(kind="bar", stacked=True, figsize=(13.5, 6.5), color=[fam_colors[f] for f in PRIMARY_FAMILIES], edgecolor="white", linewidth=0.5)
plt.title("Distribuição das Famílias Primárias de Plutchik: Moduladores Isolados vs. Modelo Completo", fontsize=12.5, fontweight="bold")
plt.xlabel("Configuração Arquitetural", fontsize=11)
plt.ylabel("Ocorrência Relativa (%)", fontsize=11)
plt.xticks(range(len(iso_labels)), iso_labels, rotation=28, ha="right", fontsize=9.5)
plt.ylim(0, 100)
plt.legend(title="Família Plutchik", bbox_to_anchor=(1.01, 1), loc="upper left", fontsize=9.5)
plt.tight_layout()
plt.savefig(os.path.join(log_dir, "ablacao_familias_primarias_plutchik.png"), dpi=300)
plt.close()

# Figura 3: Comparação Visual (Entropia Estendida & Sobrevivência com ±1 DP)
iso_num = df_runs[df_runs["Config_ID"].isin(iso_ids)].groupby("Config_ID").agg({
    "Shannon_Entropy": ["mean", "std"],
    "Survival_Rate": ["mean", "std"],
}).loc[iso_ids]

fig, axes = plt.subplots(1, 2, figsize=(16.5, 6))
axes[0].errorbar(
    range(len(iso_ids)), iso_num[("Shannon_Entropy", "mean")], yerr=iso_num[("Shannon_Entropy", "std")],
    fmt="-o", color="royalblue", ecolor="lightsteelblue", elinewidth=2.5, capsize=5, linewidth=2.2
)
axes[0].set_xticks(range(len(iso_labels)))
axes[0].set_xticklabels(iso_labels, rotation=30, ha="right", fontsize=9.5)
axes[0].set_ylabel("Entropia de Shannon Estendida (bits)", fontsize=11)
axes[0].set_title("Diversidade Emocional: Camadas Isoladas vs. Completo", fontsize=12, fontweight="bold")

axes[1].errorbar(
    range(len(iso_ids)), iso_num[("Survival_Rate", "mean")], yerr=iso_num[("Survival_Rate", "std")],
    fmt="-s", color="seagreen", ecolor="darkseagreen", elinewidth=2.5, capsize=5, linewidth=2.2
)
axes[1].set_xticks(range(len(iso_labels)))
axes[1].set_xticklabels(iso_labels, rotation=30, ha="right", fontsize=9.5)
axes[1].set_ylabel("Taxa de Sobrevivência (%)", fontsize=11)
axes[1].set_ylim(0, 105)
axes[1].set_title("Robustez Homeostática: Camadas Isoladas vs. Completo", fontsize=12, fontweight="bold")

plt.tight_layout()
plt.savefig(os.path.join(log_dir, "ablacao_moduladores_isolados_vs_completo.png"), dpi=300)
plt.close()

print(f"\nTodas as tabelas CSV e gráficos da ANOVA (300 DPI) foram salvos em: {log_dir}")