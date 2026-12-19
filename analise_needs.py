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

print(f"Carregando needs de: {dataset_path}")
if not os.path.exists(dataset_path):
  raise FileNotFoundError(f"Dataset não encontrado em: {dataset_path}")

use_cols = ["Run_ID", "NPC_ID", "Day", "Hour", "Minute", "Hunger", "Energy", "Social", "Safety", "Is_Dead"]
df = pd.read_csv(dataset_path, usecols=use_cols)
df["Config_ID"] = df["Run_ID"] % 128

# Filtra Modelo Completo (Config_ID == 127)
# df_full = df[df["Config_ID"] == 127].copy()
# OU
df_full = df.copy()
df_alive = df_full[df_full["Is_Dead"] == 0].copy()
total_npcs = df_full.groupby(["Run_ID", "NPC_ID"]).ngroups

# df_alive["Hour_Continuous"] = (df_alive["Day"] - 5) * 24 + df_alive["Hour"] + df_alive["Minute"] / 60.0
# OU
df_alive["Hour_Continuous"] = (df_alive["Day"] - 1) * 24 + df_alive["Hour"] + df_alive["Minute"] / 60.0
needs_cols = ["Hunger", "Energy", "Social", "Safety"]

print(f"\n--- Diagnóstico de Tempo em Estado Crítico: Modelo Completo (N = {total_npcs} NPCs) ---")
print(f"Hunger (> 0.70): {(df_alive['Hunger'] > 0.70).mean() * 100.0:5.1f}% do tempo | Média: {df_alive['Hunger'].mean():.3f}")
print(f"Energy (< 0.30): {(df_alive['Energy'] < 0.30).mean() * 100.0:5.1f}% do tempo | Média: {df_alive['Energy'].mean():.3f}")
print(f"Social (> 0.60): {(df_alive['Social'] > 0.60).mean() * 100.0:5.1f}% do tempo | Média: {df_alive['Social'].mean():.3f}")
print(f"Safety (< 0.40): {(df_alive['Safety'] < 0.40).mean() * 100.0:5.1f}% do tempo | Média: {df_alive['Safety'].mean():.3f}")

grouped = df_alive.groupby("Hour_Continuous")[needs_cols].agg(["mean", "std"])
grouped.columns = ["_".join(col) for col in grouped.columns]
grouped = grouped.reset_index()

sns.set_theme(style="whitegrid")
fig, axes = plt.subplots(3, 2, figsize=(16, 15))

palette = {"Hunger": "orange", "Energy": "purple", "Social": "deepskyblue", "Safety": "darkgreen"}

ax_overview = axes[0, 0]
for need in needs_cols:
  x = grouped["Hour_Continuous"]
  y = grouped[f"{need}_mean"]
  y_std = grouped[f"{need}_std"].fillna(0)
  ax_overview.plot(x, y, label=need, color=palette[need], linewidth=2)
  ax_overview.fill_between(x, np.maximum(0, y - y_std), np.minimum(1, y + y_std), color=palette[need], alpha=0.15)
ax_overview.set_title(f"Visão Geral: Todas as Necessidades - Modelo Completo (N = {total_npcs} NPCs)", fontsize=11.5, fontweight="bold")
ax_overview.set_ylabel("Valor [0, 1]", fontsize=10)
ax_overview.set_ylim(-0.05, 1.05)
ax_overview.legend(loc="upper right", fontsize=9)

individual_plots = [
    ("Hunger", axes[0, 1], "Fome (Hunger)", 0.70, "Limiar Crítico (> 0.70)"),
    ("Energy", axes[1, 0], "Energia / Sono (Energy)", 0.30, "Limiar Médio Sono (< 0.30)"),
    ("Social", axes[1, 1], "Socialização (Social)", 0.60, "Limiar Crítico (> 0.60)"),
    ("Safety", axes[2, 0], "Segurança (Safety)", 0.40, "Limiar Crítico (< 0.40)"),
]

for need, ax, title, thresh, thresh_label in individual_plots:
  x = grouped["Hour_Continuous"]
  y = grouped[f"{need}_mean"]
  y_std = grouped[f"{need}_std"].fillna(0)
  color = palette[need]

  ax.fill_between(x, np.maximum(0, y - 2 * y_std), np.minimum(1, y + 2 * y_std), color=color, alpha=0.12, label="Intervalo ±2σ (~95.5%)")
  ax.fill_between(x, np.maximum(0, y - y_std), np.minimum(1, y + y_std), color=color, alpha=0.28, label="Intervalo ±1σ (~68.3%)")
  ax.plot(x, y, label=f"Média ({need})", color=color, linewidth=2)
  ax.axhline(thresh, color="red", linestyle="--", linewidth=1.3, label=thresh_label)
  ax.set_title(title, fontsize=12, fontweight="bold")
  ax.set_ylabel("Valor [0, 1]", fontsize=10)
  ax.set_ylim(-0.05, 1.05)
  ax.legend(loc="upper right", fontsize=7.5, frameon=True)

fig.delaxes(axes[2, 1])
for ax_row in axes:
  for ax in ax_row:
    if ax is not None:
      ax.set_xlabel("Tempo Simulado (Horas a partir do Dia 5)", fontsize=10)

plt.suptitle(f"Evolução Temporal com Intervalos Gaussianos (±1σ e ±2σ) | Modelo Completo (N = {total_npcs} NPCs)", fontsize=14.5, fontweight="bold", y=0.95)
plt.tight_layout(rect=[0, 0, 1, 0.93])
output_chart = os.path.join(log_dir, "analise_needs_population_trend_panels.png")
plt.savefig(output_chart, dpi=300)
plt.close()
print(f"Gráfico painel salvo em: {output_chart}")