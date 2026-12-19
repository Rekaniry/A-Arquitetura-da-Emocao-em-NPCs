import os
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd
import seaborn as sns

user_appdata = os.path.expanduser("~")
log_dir = os.path.join(
    user_appdata, "AppData", "Roaming", "Godot", "app_userdata", "Iniciação Científica"
)
dataset_path = os.path.join(log_dir, "DATASET_MESTRE_TCC.csv")

print(f"Carregando matriz pairwise de: {dataset_path}")
if not os.path.exists(dataset_path):
  raise FileNotFoundError(f"Dataset não encontrado em: {dataset_path}")

aff_cols = [f"Aff_{j}" for j in range(12)]
use_cols = ["Run_ID", "NPC_ID", "Day", "Hour", "Minute", "Enable_SocialAffinity"] + aff_cols
df = pd.read_csv(dataset_path, usecols=use_cols)
df["Config_ID"] = df["Run_ID"] % 128

# Filtra Modelo Completo (Config_ID == 127)
# df_full = df[df["Config_ID"] == 127].copy()
# OU
df_full = df.copy()
n_agents = 12
# df_full["Hour_Continuous"] = (df_full["Day"] - 5) * 24 + df_full["Hour"] + df_full["Minute"] / 60.0
# OU
df_full["Hour_Continuous"] = (df_full["Day"] - 1) * 24 + df_full["Hour"] + df_full["Minute"] / 60.0

def extract_directed_pairs_fast(sub_df: pd.DataFrame) -> pd.DataFrame:
  records = []
  for run_id, grp in sub_df.groupby("Run_ID"):
    grp_sorted = grp.sort_values("NPC_ID")
    if len(grp_sorted) == n_agents:
      mat = grp_sorted[aff_cols].values
      asym_mat = np.abs(mat - mat.T)
      mask = ~np.eye(n_agents, dtype=bool)
      vals = mat[mask]
      asyms = asym_mat[mask]
      for v, a in zip(vals, asyms):
        records.append({"Run_ID": run_id, "A_ij": v, "Asymmetry": a})
  return pd.DataFrame(records)

min_t = df_full["Hour_Continuous"].min()
max_t = df_full["Hour_Continuous"].max()

pairs_start = extract_directed_pairs_fast(df_full[df_full["Hour_Continuous"] == min_t])
pairs_end = extract_directed_pairs_fast(df_full[df_full["Hour_Continuous"] == max_t])

print("\n--- Diagnóstico da Matriz Pairwise A_ij: Modelo Completo (Dia 5 vs. Dia 10) ---")
for label, p_df in [("Início Coleta (Dia 5)", pairs_start), ("Fim Coleta (Dia 10)", pairs_end)]:
  allies = (p_df["A_ij"] > 0.05).mean() * 100.0
  neutrals = ((p_df["A_ij"] >= -0.05) & (p_df["A_ij"] <= 0.05)).mean() * 100.0
  rivals = (p_df["A_ij"] < -0.05).mean() * 100.0
  sat_ext = (p_df["A_ij"].abs() >= 0.95).mean() * 100.0
  mean_asym = p_df["Asymmetry"].mean()
  max_asym = p_df["Asymmetry"].max()

  print(
      f"{label:22s} -> Média: {p_df['A_ij'].mean():+.3f} | DP: {p_df['A_ij'].std():.3f} | "
      f"Aliados(>0.05): {allies:5.1f}% | Neutros: {neutrals:5.1f}% | Rivais(<-0.05): {rivals:5.1f}% | "
      f"Saturação(|A|>=0.95): {sat_ext:4.1f}% | Assimetria Média |A_ij-A_ji|: {mean_asym:.3f} (Max: {max_asym:.3f})"
  )

sampled_hours = sorted(df_full["Hour_Continuous"].unique())[::6]
timeline_rows = []
for h in sampled_hours:
  p_t = extract_directed_pairs_fast(df_full[df_full["Hour_Continuous"] == h])
  if not p_t.empty:
    timeline_rows.append({
        "Hour_Continuous": h,
        "Mean_Allies": p_t[p_t["A_ij"] > 0.05]["A_ij"].mean(),
        "Mean_Rivals": p_t[p_t["A_ij"] < -0.05]["A_ij"].mean(),
        "Mean_Global": p_t["A_ij"].mean(),
        "Mean_Asymmetry": p_t["Asymmetry"].mean(),
    })
df_time = pd.DataFrame(timeline_rows)

sns.set_theme(style="whitegrid")
fig, axes = plt.subplots(1, 2, figsize=(16, 6))

sns.kdeplot(pairs_start["A_ij"], ax=axes[0], label="Início (Dia 5)", color="steelblue", fill=True, alpha=0.25, linewidth=2)
sns.kdeplot(pairs_end["A_ij"], ax=axes[0], label="Final (Dia 10)", color="darkorange", fill=True, alpha=0.25, linewidth=2)
axes[0].axvline(0.0, color="gray", linestyle="--", linewidth=1.2)
axes[0].set_xlim(-1.05, 1.05)
axes[0].set_title("Distribuição de Afinidade Direcional (A_ij) - Modelo Completo", fontsize=12, fontweight="bold")
axes[0].set_xlabel("Afinidade A_ij [-1, 1]", fontsize=11)
axes[0].set_ylabel("Densidade", fontsize=11)
axes[0].legend(loc="upper left")

axes[1].plot(df_time["Hour_Continuous"], df_time["Mean_Allies"], label="Média Aliados (A_ij > 0.05)", color="forestgreen", linewidth=2)
axes[1].plot(df_time["Hour_Continuous"], df_time["Mean_Global"], label="Média Global A_ij", color="royalblue", linestyle="--", linewidth=1.8)
axes[1].plot(df_time["Hour_Continuous"], df_time["Mean_Rivals"], label="Média Rivais (A_ij < -0.05)", color="crimson", linewidth=2)
axes[1].plot(df_time["Hour_Continuous"], df_time["Mean_Asymmetry"], label="Assimetria Média |A_ij - A_ji|", color="purple", linestyle=":", linewidth=2.2)
axes[1].axhline(0.0, color="gray", linestyle="-", alpha=0.4)
axes[1].set_title("Trajetória Temporal de Alianças, Rivalidades e Assimetria", fontsize=12, fontweight="bold")
axes[1].set_xlabel("Tempo Simulado (Horas a partir do Dia 5)", fontsize=11)
axes[1].set_ylabel("Valor / Magnitude", fontsize=11)
axes[1].legend(loc="best", fontsize=9)

plt.tight_layout()
output_chart = os.path.join(log_dir, "analise_pairwise_evolution.png")
plt.savefig(output_chart, dpi=300)
plt.close()
print(f"\nGráfico salvo em: {output_chart}")