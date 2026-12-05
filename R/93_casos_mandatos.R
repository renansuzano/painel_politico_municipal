# 93_casos_mandatos.R — painel por mandato de municípios selecionados ---------
# Compara o padrão de gasto por mandato, especificando os partidos do prefeito,
# primeiro dentro de cada município (mandato a mandato) e depois entre os
# municípios (desvio em relação à média do grupo).
# Depende do painel (R/90_painel.R).
# Saídas em output/casos/:
#   painel_mandatos.csv    município × mandato
#   variacao_intra.csv     variação entre mandatos consecutivos no mesmo município
#   comparacao_entre.csv   desvio de cada município em relação à média do grupo
#   fig_grupos.png, fig_funcoes.png

source(here::here("R", "00_setup.R"))

# Municípios do teste (código IBGE) ---------------------------------------------
casos <- c(
  "3303302",   # Niterói
  "3304904",   # São Gonçalo
  "3301702",   # Duque de Caxias
  "3303500"    # Nova Iguaçu
)

dir_casos <- file.path(dir_output, "casos")
dir.create(dir_casos, showWarnings = FALSE, recursive = TRUE)

painel <- read_parquet(file.path(dir_output, "painel_politico_municipal.parquet"))

# Nomes dos municípios (malha gerada pelo R/92_dados_site.R)
arq_nomes <- file.path(dir_raw, "malha_municipios_2020_nomes.rds")
nomes <- if (file.exists(arq_nomes)) {
  readRDS(arq_nomes) |> sf::st_drop_geometry() |> select(cod_ibge, municipio = nome)
} else {
  tibble(cod_ibge = casos, municipio = casos)
}

# Variáveis -------------------------------------------------------------------
funcoes <- c(
  legislativo = "desp_legislativo_pct", assistencia = "desp_assistencia_pct",
  saude       = "desp_saude_pct",       educacao    = "desp_educacao_pct",
  urbanismo   = "desp_urbanismo_pct",   habitacao   = "desp_habitacao_pct",
  saneamento  = "desp_saneamento_pct"
)
fiscais <- c("autonomia_fiscal", "dependencia_fpm", "receita_corrente_pc",
             "desp_pessoal_pct", "investimento_pct")

base <- painel |>
  filter(cod_ibge %in% casos, ano >= 2001) |>
  left_join(nomes, by = "cod_ibge") |>
  mutate(
    mandato_ini = ano - ((ano - 1L) %% 4L),
    mandato     = paste0(mandato_ini, "-", mandato_ini + 3L),
    # Grupos de funções (H1)
    nao_vinculada = desp_assistencia_pct + desp_habitacao_pct,
    vinculada     = desp_saude_pct + desp_educacao_pct,
    urbano        = desp_urbanismo_pct + desp_saneamento_pct
  )

stopifnot("Algum código de município não foi encontrado no painel" =
            all(casos %in% base$cod_ibge))

grupos <- c("nao_vinculada", "vinculada", "urbano")
vars   <- c(grupos, unname(funcoes), fiscais)

# 1. Painel por mandato -------------------------------------------------------------
# Partidos: todos os que governaram no mandato (1º de julho de cada ano), na
# ordem; bloco: o do prefeito no 1º ano do mandato.
painel_mandatos <- base |>
  arrange(cod_ibge, ano) |>
  group_by(cod_ibge, municipio, mandato, mandato_ini) |>
  summarise(
    partidos   = paste(unique(na.omit(sigla_partido_prefeito)), collapse = " / "),
    bloco      = first(bloco_prefeito),
    prefeitos  = paste(unique(na.omit(nome_prefeito)), collapse = " / "),
    reeleito   = first(reeleito),
    margem_esquerda = first(margem_esquerda),
    troca_no_mandato = as.integer(n_distinct(na.omit(id_pleito_prefeito)) > 1),
    anos_com_gasto = sum(!is.na(desp_saude_pct)),
    across(all_of(vars), \(x) mean(x, na.rm = TRUE)),
    .groups = "drop"
  ) |>
  mutate(across(all_of(vars), \(x) ifelse(is.nan(x), NA_real_, x)),
         partidos = na_if(partidos, "")) |>
  arrange(municipio, mandato_ini)

# 2. Comparação dentro de cada município: mandato a mandato -----------------------
variacao_intra <- painel_mandatos |>
  group_by(cod_ibge, municipio) |>
  arrange(mandato_ini, .by_group = TRUE) |>
  mutate(
    transicao = if_else(is.na(lag(partidos)) | is.na(partidos), NA_character_,
                        paste0(lag(partidos), " → ", partidos,
                               " (", lag(bloco), " → ", bloco, ")")),
    tipo_transicao = case_when(
      is.na(lag(bloco)) | is.na(bloco)               ~ NA_character_,
      lag(bloco) == "esquerda" & bloco == "esquerda" ~ "segue na esquerda",
      lag(bloco) == "esquerda"                       ~ "saiu da esquerda",
      bloco == "esquerda"                            ~ "entrou na esquerda",
      TRUE                                           ~ "segue fora da esquerda"
    ),
    across(all_of(vars), \(x) x - lag(x), .names = "dif_{.col}")
  ) |>
  filter(!is.na(lag(mandato_ini))) |>
  ungroup() |>
  select(municipio, mandato, transicao, tipo_transicao, starts_with("dif_"))

# 3. Comparação entre municípios: desvio em relação à média do grupo -------------
comparacao_entre <- painel_mandatos |>
  group_by(mandato) |>
  mutate(across(all_of(vars), \(x) x - mean(x, na.rm = TRUE), .names = "desvio_{.col}"),
         ordem_nao_vinculada = rank(-nao_vinculada, na.last = "keep")) |>
  ungroup() |>
  select(municipio, mandato, partidos, bloco, ordem_nao_vinculada, starts_with("desvio_"))

# Salvar tabelas (proporções em %, 2 casas) ----------------------------------------
em_pct <- function(df) {
  df |> mutate(across(where(is.numeric) & !any_of(c("mandato_ini", "reeleito",
                       "troca_no_mandato", "anos_com_gasto", "ordem_nao_vinculada",
                       "receita_corrente_pc", "desvio_receita_corrente_pc",
                       "dif_receita_corrente_pc", "margem_esquerda")),
                      \(x) round(100 * x, 2)),
                across(any_of(c("receita_corrente_pc", "desvio_receita_corrente_pc",
                                "dif_receita_corrente_pc", "margem_esquerda")),
                       \(x) round(x, 1)))
}
write_csv(em_pct(painel_mandatos),  file.path(dir_casos, "painel_mandatos.csv"))
write_csv(em_pct(variacao_intra),   file.path(dir_casos, "variacao_intra.csv"))
write_csv(em_pct(comparacao_entre), file.path(dir_casos, "comparacao_entre.csv"))

# Gráficos ---------------------------------------------------------------------
cores_bloco <- c(esquerda = "#c0392b", centro = "#f1c40f", direita = "#2c3e50")

grafico <- function(dados, vars_plot, rotulos, arquivo, ncol) {
  longo <- dados |>
    select(municipio, mandato, partidos, bloco, all_of(vars_plot)) |>
    tidyr::pivot_longer(all_of(vars_plot), names_to = "variavel", values_to = "valor") |>
    mutate(variavel = factor(rotulos[variavel], levels = rotulos),
           valor = 100 * valor)

  g <- ggplot(longo, aes(mandato, valor, group = municipio)) +
    geom_line(aes(colour = municipio), linewidth = 0.8) +
    geom_point(aes(fill = bloco), shape = 21, size = 3, colour = "white") +
    geom_text(aes(label = partidos), size = 2.3, vjust = -1.1, colour = "grey30",
              check_overlap = TRUE) +
    facet_wrap(~ variavel, scales = "free_y", ncol = ncol) +
    scale_fill_manual(values = cores_bloco, na.value = "grey80") +
    scale_colour_manual(values = c("#7c3aed", "#0891b2", "#65a30d", "#ea580c")) +
    labs(x = NULL, y = "% da despesa por função (média do mandato)",
         fill = "Bloco do prefeito (ponto)", colour = "Município (linha)",
         caption = "Despesa por função a partir de 2002; mandato 2025-2028 só com 2025.") +
    theme_minimal(base_size = 11) +
    theme(legend.position = "bottom", axis.text.x = element_text(angle = 45, hjust = 1))

  ggsave(file.path(dir_casos, arquivo), g, width = 11, height = 7, dpi = 200, bg = "white")
  g
}

fig_grupos <- grafico(
  painel_mandatos, grupos,
  c(nao_vinculada = "Não vinculadas (assistência + habitação)",
    vinculada     = "Vinculadas (saúde + educação)",
    urbano        = "Urbano (urbanismo + saneamento)"),
  "fig_grupos.png", ncol = 3
)

fig_funcoes <- grafico(
  painel_mandatos, unname(funcoes),
  setNames(c("Legislativa", "Assistência social", "Saúde", "Educação",
             "Urbanismo", "Habitação", "Saneamento"), unname(funcoes)),
  "fig_funcoes.png", ncol = 4
)

# Resumo no console ------------------------------------------------------------------
painel_mandatos |>
  transmute(municipio, mandato, partidos, bloco,
            `não vinc. %` = round(100 * nao_vinculada, 1),
            `vinc. %`     = round(100 * vinculada, 1),
            `autonomia %` = round(100 * autonomia_fiscal, 1)) |>
  print(n = 40, width = 200)

message("Tabelas e gráficos salvos em output/casos/")
