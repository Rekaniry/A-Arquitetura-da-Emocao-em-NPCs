import glob
import os
import pandas as pd

user_appdata = os.path.expanduser('~')
log_dir = os.path.join(
    user_appdata, 'AppData', 'Roaming', 'Godot', 'app_userdata', 'Iniciação Científica'
)

print(f'Procurando arquivos CSV em: {log_dir}')

search_pattern = os.path.join(log_dir, 'TOTAL_LOG_RUN_*.csv')
all_files = glob.glob(search_pattern)

if not all_files:
  print('Nenhum arquivo CSV encontrado!')
else:
  df_list = []

  for filename in all_files:
    df = pd.read_csv(filename, skiprows=1)

    basename = os.path.basename(filename)
    run_id = int(basename.split('_')[3].replace('.csv', ''))
    df['Run_ID'] = run_id

    # Decodificação bitwise das 7 camadas moduladoras
    df['Enable_Drives'] = (run_id & 1) != 0
    df['Enable_OCEAN'] = (run_id & 2) != 0
    df['Enable_Hofstede'] = (run_id & 4) != 0
    df['Enable_Climate'] = (run_id & 8) != 0
    df['Enable_EnvironmentalStress'] = (run_id & 16) != 0
    df['Enable_BiologicalSex'] = (run_id & 32) != 0
    df['Enable_SocialAffinity'] = (run_id & 64) != 0

    df_list.append(df)

  master_df = pd.concat(df_list, ignore_index=True)

  sort_cols = ['Run_ID', 'NPC_ID', 'Day', 'Hour']
  if 'Minute' in master_df.columns:
    sort_cols.append('Minute')
  master_df = master_df.sort_values(by=sort_cols)

  output_path = os.path.join(log_dir, 'DATASET_MESTRE_TCC.csv')
  master_df.to_csv(output_path, index=False)

  aff_cols = [c for c in master_df.columns if c.startswith('Aff_')]
  total_npcs = master_df.groupby(['Run_ID', 'NPC_ID']).ngroups

  print(f'\nSucesso! {len(all_files)} arquivos unificados ({total_npcs} NPCs totais).')
  print(f'Colunas pairwise detectadas: {len(aff_cols)} ({aff_cols[0] if aff_cols else "Nenhuma"} .. {aff_cols[-1] if aff_cols else ""})')
  print(f'Dataset mestre salvo em: {output_path}')
  print(f'Total de linhas consolidadas: {len(master_df):,}')