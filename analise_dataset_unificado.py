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

print(f"Carregando colunas de NTs de: {dataset_path}")
if not os.path.exists(dataset_path):
  raise FileNotFoundError(f"Arquivo mestre não encontrado em: {dataset_path}")

use_cols = ["Run_ID", "NPC_ID", "DA", "5HT", "NA", "Emotion", "Is_Dead"]
df = pd.read_csv(dataset_path, usecols=use_cols)

# Filtra o Modelo Completo (todas as 7 camadas ativas: Run_ID % 128 == 127)
df["Config_ID"] = df["Run_ID"] % 128
# df_full = df[df["Config_ID"] == 127].copy()
# OU
df_full = df.copy()

df_alive = df_full[df_full["Is_Dead"] == 0]
total_npcs = df_full.groupby(["Run_ID", "NPC_ID"]).ngroups
nt_cols = ["DA", "5HT", "NA"]

stats = df_alive[nt_cols].describe(percentiles=[0.25, 0.5, 0.75])
print(f"\n--- Estatísticas Descritivas: Modelo Completo (Agentes Vivos | {total_npcs} NPCs) ---")
print(stats)

print("\n--- Diagnóstico de Dispersão e Saturação nos Extremos (Modelo Completo) ---")
for col in nt_cols:
  mean_val = df_alive[col].mean()
  std_val = df_alive[col].std()
  median_val = df_alive[col].median()
  sat_low = (df_alive[col] <= 0.01).mean() * 100.0
  sat_high = (df_alive[col] >= 0.99).mean() * 100.0
  sat_total = sat_low + sat_high
  status = "OK" if sat_total < 25.0 else ("ATENÇÃO" if sat_total < 35.0 else "SATURADO")

  print(
      f"{col:3s} -> Média: {mean_val:.3f} | DP: {std_val:.3f} | Mediana: {median_val:.3f} | "
      f"Piso(<=0.01): {sat_low:5.1f}% | Teto(>=0.99): {sat_high:5.1f}% | "
      f"Total Extremos: {sat_total:5.1f}% [{status}]"
  )

sns.set_theme(style="whitegrid")
fig, axes = plt.subplots(1, 3, figsize=(18, 5))

for i, col in enumerate(nt_cols):
  sns.histplot(
      df_alive[col],
      bins=20,
      kde=True,
      ax=axes[i],
      color="skyblue",
      stat="probability",
  )
  axes[i].axvline(df_alive[col].mean(), color="red", linestyle="--", linewidth=2, label=f"Média: {df_alive[col].mean():.3f}")
  axes[i].axvline(df_alive[col].median(), color="green", linestyle=":", linewidth=2, label=f"Mediana: {df_alive[col].median():.3f}")
  axes[i].set_title(f"Distribuição de {col} - Modelo Completo (N = {len(df_alive):,})", fontsize=12, fontweight="bold")
  axes[i].set_xlabel(f"Valor de {col}", fontsize=11)
  axes[i].set_ylabel("Probabilidade / Densidade Relativa", fontsize=11)
  axes[i].legend(loc="upper right")

plt.tight_layout()
plt.savefig(os.path.join(log_dir, "analise_dataset_unificado_NT_distributions.png"), dpi=300)
plt.close()

fig, ax = plt.subplots(figsize=(8, 6))
sns.boxplot(data=df_alive[nt_cols], palette="Set2", ax=ax)
ax.set_title(f"Boxplot dos Neurotransmissores - Modelo Completo ({total_npcs} NPCs)", fontsize=13, fontweight="bold")
ax.set_ylabel("Valor no Espaço Homeostático [0, 1]", fontsize=11)
plt.tight_layout()
plt.savefig(os.path.join(log_dir, "analise_dataset_unificado_NT_boxplots.png"), dpi=300)
plt.close()

print(f"\nGráficos do Modelo Completo salvos com sucesso em: {log_dir}")