# 04_emendas.R — Módulo 4: emendas parlamentares (custeio × investimento) -------
# Fonte: Portal da Transparência (CGU), arquivo "Emendas parlamentares por
# Documentos de Despesa", que traz o grupo de despesa (custeio × investimento),
# a modalidade de aplicação e o código IBGE do município de aplicação.
#
# Download (manual; o Portal não tem API sem cadastro para esse arquivo):
#   https://portaldatransparencia.gov.br/download-de-dados/emendas-parlamentares-documentos
#   Baixe o zip de cada ano e descompacte os CSVs em data/raw/emendas/
# Dicionário de dados:
#   https://portaldatransparencia.gov.br/dicionario-de-dados/emendas-parlamentares-por-documento
#
# Saídas:
#   data/processed/emendas.parquet   (município × ano do pagamento)
#   output/diagnostico_emendas.txt

source(here::here("R", "00_setup.R"))
source(here::here("R", "fn_financas.R"))   # fatores_ipca()
source(here::here("R", "fn_emendas.R"))

ano_base <- 2024   # mesmos reais constantes do módulo 3

# 1. Leitura ---------------------------------------------------------------------
dir_emendas <- file.path(dir_raw, "emendas")
arquivos <- list.files(dir_emendas, pattern = "\\.csv$", full.names = TRUE,
                       ignore.case = TRUE)
if (length(arquivos) == 0) {
  stop("Nenhum CSV em ", dir_emendas, ".\n",
       "Baixe os arquivos anuais em https://portaldatransparencia.gov.br/",
       "download-de-dados/emendas-parlamentares-documentos e descompacte ",
       "nessa pasta.", call. = FALSE)
}
docs <- le_emendas_documentos(arquivos)

# 2. Processamento -------------------------------------------------------------------
emendas <- prepara_emendas(docs)
anos_em <- sort(unique(emendas$ano))

# População (mesmo cache do módulo 3)
arq_pop <- file.path(dir_raw, "ibge_populacao_2000_2025.rds")
pop <- readRDS(arq_pop) |>
  transmute(cod_ibge = as.character(id_municipio), ano = as.integer(ano),
            populacao = as.numeric(populacao))

fatores <- fatores_ipca(anos_em, ano_base)
painel_emendas <- monta_emendas(emendas, pop, fatores)

write_parquet(painel_emendas, file.path(dir_processed, "emendas.parquet"))

# 3. Diagnóstico ------------------------------------------------------------------
diag <- diagnostico_emendas(docs, emendas)
sink(file.path(dir_output, "diagnostico_emendas.txt"))
cat("Módulo 4 — emendas parlamentares\n")
cat("Arquivos lidos:", length(arquivos), "| documentos:", nrow(docs),
    "| pagamentos:", nrow(emendas), "| anos:", paste(range(anos_em), collapse = "-"), "\n\n")
cat("Valores distintos de 'Tipo de Emenda' e classificação usada:\n")
print(diag$classif_tipos, n = Inf)
cat("\nValor pago por grupo de despesa:\n")
print(diag$grupos_distintos, n = Inf)
cat("\nValor pago sem município de aplicação (fica fora do painel), por ano:\n")
print(diag$sem_municipio, n = Inf)
sink()

message("emendas.parquet: ", nrow(painel_emendas), " linhas (município × ano)")
