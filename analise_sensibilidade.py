import math
import os
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd
import seaborn as sns

def _betacf(a: float, b: float, x: float) -> float:
  max_iter = 200
  eps = 3.0e-14
  fpmin = 1.0e-300
  qab, qap, qam = a + b, a + 1.0, a - 1.0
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

user_appdata = os.path.expanduser("~")
log_dir = os.path.join(
    user_appdata, "AppData", "Roaming", "Godot", "app_userdata", "Iniciação Científica"
)

CONDITIONS = {
    0: ("Baseline (Calibrado)", "b", "0%"),
    1: ("Taxa de Fome (h_decay)", "0.8b", "-20%"),
    2: ("Taxa de Fome (h_decay)", "1.2b", "+20%"),
    3: ("Gasto Energético (e_decay)", "0.8b", "-20%"),
    4: ("Gasto Energético (e_decay)", "1.2b", "+20%"),
    5: ("Decaimento Segurança (safe_decay)", "0.8b", "-20%"),
    6: ("Decaimento Segurança (safe_decay)", "1.2b", "+20%"),
    7: ("Carência Social (soc_decay)", "0.8b", "-20%"),
    8: ("Carência Social (soc_decay)", "1.2b", "+20%"),
    9: ("Teto Modulação 7 Fatores (alpha_cap)", "0.8b", "-20%"),
    10: ("Teto Modulação 7 Fatores (alpha_cap)", "1.2b", "+20%"),
    11: ("Arrefecimento Social (aff_decay)", "0.8b", "-20%"),
    12: ("Arrefecimento Social (aff_decay)", "1.2b", "+20%"),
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

aff_cols = [f"Aff_{j}" for j in range(12)]
records = []

print(f"Lendo os 130 runs da Análise de Sensibilidade em: {log_dir}")
for run_id in range(130):
  fpath = os.path.join(log_dir, f"TOTAL_LOG_RUN_{run_id}.csv")
  if not os.path.exists(fpath):
    raise FileNotFoundError(f"Arquivo não encontrado: {fpath}")

  df = pd.read_csv(fpath, skiprows=1)
  cond_idx = run_id // 10
  param_name, mult_lbl, pct_lbl = CONDITIONS[cond_idx]

  last_npc = df.groupby("NPC_ID").last().reset_index()
  survival_rate = (1.0 - last_npc["Is_Dead"].mean()) * 100.0

  alive = df[df["Is_Dead"] == 0]
  living_emos = alive[alive["Emotion"] != "Dead"]["Emotion"]
  probs_ext = living_emos.value_counts(normalize=True).values
  shannon_ext = float(-np.sum(probs_ext * np.log2(probs_ext + 1e-12)))
  active_states = int(living_emos.nunique())

  living_prim = living_emos.map(PRIMARY_FAMILY_MAP).fillna("Neutral")
  probs_prim = living_prim.value_counts(normalize=True).values
  shannon_prim_norm = float(-np.sum(probs_prim * np.log2(probs_prim + 1e-12)) / np.log2(9.0))

  mat = last_npc.sort_values("NPC_ID")[aff_cols].values
  mask = ~np.eye(12, dtype=bool)
  social_pol = float(np.mean(np.abs(mat[mask])))

  records.append({
      "Run_ID": run_id,
      "Cond_ID": cond_idx,
      "Parametro": param_name,
      "Nivel": mult_lbl,
      "Perturbacao": pct_lbl,
      "Survival_Rate": survival_rate,
      "Prim_Entropy_Norm": shannon_prim_norm,
      "Shannon_Entropy": shannon_ext,
      "Active_States": active_states,
      "Social_Polarization": social_pol,
  })

df_sens = pd.DataFrame(records)
base_df = df_sens[df_sens["Cond_ID"] == 0]

summary_rows = []
for cid in range(13):
  sub = df_sens[df_sens["Cond_ID"] == cid]
  p_name, m_lbl, pct_lbl = CONDITIONS[cid]

  _, p_surv = welch_ttest(sub["Survival_Rate"].values, base_df["Survival_Rate"].values) if cid > 0 else (0.0, 1.0)
  _, p_ent = welch_ttest(sub["Shannon_Entropy"].values, base_df["Shannon_Entropy"].values) if cid > 0 else (0.0, 1.0)
  _, p_soc = welch_ttest(sub["Social_Polarization"].values, base_df["Social_Polarization"].values) if cid > 0 else (0.0, 1.0)

  summary_rows.append({
      "Cond_ID": cid,
      "Parametro": p_name,
      "Perturbacao": pct_lbl,
      "Sobrev_%": f"{sub['Survival_Rate'].mean():.2f}±{sub['Survival_Rate'].std():.2f}",
      "p_Sobrev": f"{p_surv:.3f}" if cid > 0 else "-",
      "Prim_Ent": f"{sub['Prim_Entropy_Norm'].mean():.3f}±{sub['Prim_Entropy_Norm'].std():.3f}",
      "Ext_Ent_bits": f"{sub['Shannon_Entropy'].mean():.3f}±{sub['Shannon_Entropy'].std():.3f}",
      "p_Ent": f"{p_ent:.3f}" if cid > 0 else "-",
      "Estados_Unicos": f"{sub['Active_States'].mean():.1f}",
      "Social_Pol": f"{sub['Social_Polarization'].mean():.3f}±{sub['Social_Polarization'].std():.3f}",
      "p_Social": f"{p_soc:.3f}" if cid > 0 else "-",
  })

df_summary = pd.DataFrame(summary_rows)
csv_out = os.path.join(log_dir, "TABELA_SENSIBILIDADE_PARAMETRICA_20PCT.csv")
df_summary.to_csv(csv_out, index=False)

print("\n==========================================================================================")
print("ANÁLISE DE SENSIBILIDADE PARAMÉTRICA LOCAL (OFAT ±20% | 10 SEEDS POR CONDIÇÃO)")
print("==========================================================================================")
print(df_summary.to_string(index=False))

# Gráfico Comparativo de Robustez (±20% vs. Baseline)
sns.set_theme(style="whitegrid")
fig, axes = plt.subplots(1, 3, figsize=(18, 5.5))

param_labels = ["h_decay", "e_decay", "safe_decay", "soc_decay", "alpha_cap", "aff_decay"]
low_ids = [1, 3, 5, 7, 9, 11]
high_ids = [2, 4, 6, 8, 10, 12]
x = np.arange(len(param_labels))
width = 0.35

for ax, col, title, ylabel, ylim in [
    (axes[0], "Survival_Rate", "Robustez Homeostática (Sobrevivência %)", "Sobrevivência (%)", (70, 105)),
    (axes[1], "Shannon_Entropy", "Entropia Emocional Estendida (bits)", "Entropia (bits)", (3.5, 4.5)),
    (axes[2], "Social_Polarization", "Polarização Social Média |A_ij|", "Polarização |A_ij|", (0.4, 0.9)),
]:
  base_mean = base_df[col].mean()
  low_means = [df_sens[df_sens["Cond_ID"] == i][col].mean() for i in low_ids]
  low_stds = [df_sens[df_sens["Cond_ID"] == i][col].std() for i in low_ids]
  high_means = [df_sens[df_sens["Cond_ID"] == i][col].mean() for i in high_ids]
  high_stds = [df_sens[df_sens["Cond_ID"] == i][col].std() for i in high_ids]

  ax.bar(x - width / 2, low_means, width, yerr=low_stds, capsize=4, label="-20% (0.8b)", color="cornflowerblue")
  ax.bar(x + width / 2, high_means, width, yerr=high_stds, capsize=4, label="+20% (1.2b)", color="darkorange")
  ax.axhline(base_mean, color="crimson", linestyle="--", linewidth=1.8, label=f"Baseline ({base_mean:.2f})")
  ax.set_xticks(x)
  ax.set_xticklabels(param_labels, rotation=25, ha="right", fontsize=10)
  ax.set_title(title, fontsize=11.5, fontweight="bold")
  ax.set_ylabel(ylabel, fontsize=10.5)
  ax.set_ylim(ylim)
  ax.legend(loc="best", fontsize=8.5)

plt.suptitle("Análise de Sensibilidade Paramétrica (±20% | N = 130 Runs, 1.560 NPCs)", fontsize=14, fontweight="bold", y=0.98)
plt.tight_layout(rect=[0, 0, 1, 0.93])
png_out = os.path.join(log_dir, "sensibilidade_parametros_ofat.png")
plt.savefig(png_out, dpi=300)
plt.close()

print(f"\nTabela CSV e gráfico de sensibilidade salvos em: {log_dir}")