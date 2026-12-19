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

print(f"Carregando emoções de: {dataset_path}")
if not os.path.exists(dataset_path):
  raise FileNotFoundError(f"Dataset não encontrado em: {dataset_path}")

use_cols = ["Run_ID", "NPC_ID", "Emotion", "Is_Dead"]
df = pd.read_csv(dataset_path, usecols=use_cols)
df["Config_ID"] = df["Run_ID"] % 128

# Filtra Modelo Completo (Config_ID == 127)
# df_full = df[df["Config_ID"] == 127].copy()
# OU
df_full = df.copy()
total_npcs = df_full.groupby(["Run_ID", "NPC_ID"]).ngroups

last_records = df_full.groupby(["Run_ID", "NPC_ID"]).last().reset_index()
dead_count = int((last_records["Is_Dead"] == 1).sum())
survival_rate = ((total_npcs - dead_count) / max(total_npcs, 1)) * 100.0

df_living = df_full[df_full["Emotion"] != "Dead"]
emotion_counts = df_full["Emotion"].value_counts()
emotion_pcts = df_full["Emotion"].value_counts(normalize=True) * 100

probs_living = df_living["Emotion"].value_counts(normalize=True).values
shannon_bits = -np.sum(probs_living * np.log2(probs_living + 1e-12))
max_entropy = np.log2(25.0)
shannon_norm = shannon_bits / max_entropy
active_states = df_living["Emotion"].nunique()

emotion_summary = pd.DataFrame(
    {"Contagem": emotion_counts, "Percentual (%)": emotion_pcts}
).reset_index()
emotion_summary.columns = ["Emotion", "Contagem", "Percentual (%)"]

print(f"\n--- Equilíbrio Emocional e Sobrevivência: Modelo Completo (N = {total_npcs} NPCs) ---")
print(f"Taxa de Sobrevivência Final (Dia 10): {survival_rate:.2f}% ({total_npcs - dead_count}/{total_npcs} vivos)")
print(f"Cobertura Emocional Ativa: {active_states}/25 estados distintos")
print(f"Entropia de Shannon (Estados Vivos): {shannon_bits:.3f} bits (Normalizada: {shannon_norm:.3f} / 1.000)")
print(f"Estado Mais Frequente: {emotion_pcts.index[0]} ({emotion_pcts.iloc[0]:.2f}%)")
print("\n--- Distribuição das Emoções de Plutchik (Modelo Completo) ---")
print(emotion_summary.to_string(index=False))

sns.set_theme(style="whitegrid")
plt.figure(figsize=(14, 6))
ax = sns.barplot(
    data=emotion_summary,
    x="Emotion",
    y="Percentual (%)",
    palette="viridis",
    hue="Emotion",
    legend=False,
)
plt.title(
    f"Distribuição Percentual das Emoções de Plutchik - Modelo Completo (N = {total_npcs} NPCs | "
    f"H = {shannon_bits:.2f} bits | Sobrevivência = {survival_rate:.1f}%)",
    fontsize=12.5,
    fontweight="bold",
)
plt.xlabel("Estados da Roda de Emoções de Plutchik", fontsize=11)
plt.ylabel("Ocorrência Relativa (%)", fontsize=11)
plt.xticks(rotation=45, ha="right", fontsize=10)

for p in ax.patches:
  height = p.get_height()
  if height > 0.5:
    ax.annotate(f"{height:.1f}%", (p.get_x() + p.get_width() / 2.0, height), ha="center", va="bottom", fontsize=9)

plt.tight_layout()
output_chart = os.path.join(log_dir, "analise_emotions_global_distribution.png")
plt.savefig(output_chart, dpi=300)
plt.close()
print(f"\nGráfico salvo em: {output_chart}")