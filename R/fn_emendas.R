# fn_emendas.R — funções do módulo 4 (emendas parlamentares) ------------------

# 1. Leitura ------------------------------------------------------------------
# Lê um ou mais CSVs de "Emendas parlamentares por Documentos de Despesa" do
# Portal da Transparência (separador ";", decimal ",", codificação Latin-1).
# Mantém só as colunas usadas no módulo.
le_emendas_documentos <- function(arquivos) {
  purrr::map_dfr(arquivos, function(f) {
    readr::read_delim(
      f, delim = ";", col_types = readr::cols(.default = "c"),
      locale = readr::locale(encoding = "latin1", decimal_mark = ",",
                             grouping_mark = "."),
      progress = FALSE
    ) |>
      janitor::clean_names() |>
      seleciona_colunas_emendas() |>
      dplyr::mutate(arquivo = basename(f))
  })
}

# Localiza cada coluna por padrão no nome (após clean_names), para tolerar
# pequenas variações de redação entre anos do Portal. Para se a coluna não existir.
colunas_emendas <- c(
  codigo_emenda  = "^codigo_da_emenda$",
  codigo_autor   = "^codigo_do_autor",
  nome_autor     = "^nome_do_autor",
  tipo_emenda    = "^tipo_d[ae]_emenda$",
  data_documento = "^data_documento$",
  fase_despesa   = "^fase_da_despesa$",
  cod_ibge       = "^codigo_ibge.*aplicacao",
  uf_aplicacao   = "^uf_de_aplicacao",
  cod_grupo      = "^codigo_grupo_despesa$",
  cod_modalidade = "^codigo_modalidade",
  cod_funcao     = "^codigo_funcao$",
  valor_pago     = "^valor_pago$"
)

seleciona_colunas_emendas <- function(df) {
  achadas <- vapply(colunas_emendas, function(p) {
    hit <- grep(p, names(df), value = TRUE)
    if (length(hit) == 0) NA_character_ else hit[1]
  }, character(1))
  if (anyNA(achadas)) {
    stop("Colunas não encontradas no arquivo do Portal: ",
         paste(names(achadas)[is.na(achadas)], collapse = ", "),
         ". Confira o cabeçalho e ajuste 'colunas_emendas' em fn_emendas.R.",
         call. = FALSE)
  }
  df |> dplyr::select(dplyr::all_of(achadas))
}

# Converte valores no formato brasileiro ("1.234,56") em número
num_br <- function(x) {
  x <- gsub("\\.", "", x)
  as.numeric(gsub(",", ".", x))
}

# 2. Classificações -------------------------------------------------------------
# Tipo de emenda. Os rótulos vêm do campo "Tipo de Emenda" do Portal; conferir
# os valores distintos no diagnóstico (output/diagnostico_emendas.txt) e
# ajustar os padrões se o Portal mudar a redação.
classifica_tipo <- function(tipo) {
  t <- tolower(stringi::stri_trans_general(tipo, "Latin-ASCII"))
  dplyr::case_when(
    grepl("individual", t) & grepl("especia", t)  ~ "ind_especial",
    grepl("individual", t) & grepl("finalidade", t) ~ "ind_finalidade",
    grepl("individual", t)                        ~ "ind_outra",
    grepl("bancada", t)                           ~ "bancada",
    grepl("comiss", t)                            ~ "comissao",
    grepl("relator", t)                           ~ "relator",
    TRUE                                          ~ "outro"
  )
}

# Grupo de natureza de despesa (1 a 6) -> custeio, investimento ou outro.
# 3 = outras despesas correntes (custeio); 4 = investimentos;
# 1, 2, 5, 6 = pessoal, juros, inversões financeiras e amortização (raros em
# emendas; ficam em "outro").
classifica_grupo <- function(cod_grupo) {
  dplyr::case_when(
    cod_grupo == "3" ~ "custeio",
    cod_grupo == "4" ~ "investimento",
    TRUE             ~ "outro"
  )
}

# Funções orçamentárias destacadas no painel (código de 2 dígitos)
funcoes_emendas <- c(saude = "10", assistencia = "08", educacao = "12",
                     urbanismo = "15", agricultura = "20")

# 3. Preparação ------------------------------------------------------------------
# Mantém documentos de pagamento com município de aplicação identificado.
# O ano é o do pagamento (data do documento), que é quando o recurso chega.
prepara_emendas <- function(docs) {
  docs |>
    dplyr::filter(grepl("pagamento", tolower(fase_despesa))) |>
    dplyr::mutate(
      valor_pago = num_br(valor_pago),
      ano        = as.integer(substr(data_documento, 7, 10)),  # dd/mm/aaaa
      cod_ibge   = gsub("\\D", "", cod_ibge),
      cod_funcao = stringr::str_pad(gsub("\\D", "", cod_funcao), 2, pad = "0"),
      tipo       = classifica_tipo(tipo_emenda),
      grupo      = classifica_grupo(gsub("\\D", "", cod_grupo))
    )
}

# 4. Agregação município × ano ---------------------------------------------------
monta_emendas <- function(emendas, pop, fatores) {
  base <- emendas |> dplyr::filter(nchar(cod_ibge) == 7, !is.na(valor_pago))

  total <- base |>
    dplyr::group_by(cod_ibge, ano) |>
    dplyr::summarise(
      emendas_total = sum(valor_pago),
      n_emendas     = dplyr::n_distinct(codigo_emenda),
      n_autores     = dplyr::n_distinct(codigo_autor),
      .groups = "drop"
    )

  por_tipo <- base |>
    dplyr::group_by(cod_ibge, ano, tipo) |>
    dplyr::summarise(v = sum(valor_pago), .groups = "drop") |>
    tidyr::pivot_wider(names_from = tipo, values_from = v,
                       names_prefix = "emendas_", values_fill = 0)

  por_grupo <- base |>
    dplyr::group_by(cod_ibge, ano, grupo) |>
    dplyr::summarise(v = sum(valor_pago), .groups = "drop") |>
    tidyr::pivot_wider(names_from = grupo, values_from = v,
                       names_prefix = "emendas_", values_fill = 0)

  por_funcao <- base |>
    dplyr::filter(cod_funcao %in% funcoes_emendas) |>
    dplyr::mutate(funcao = names(funcoes_emendas)[match(cod_funcao, funcoes_emendas)]) |>
    dplyr::group_by(cod_ibge, ano, funcao) |>
    dplyr::summarise(v = sum(valor_pago), .groups = "drop") |>
    tidyr::pivot_wider(names_from = funcao, values_from = v,
                       names_prefix = "emendas_", values_fill = 0)

  # Garante todas as colunas, mesmo que alguma categoria não apareça nos dados
  todas <- c(paste0("emendas_", c("ind_especial", "ind_finalidade", "ind_outra",
                                   "bancada", "comissao", "relator", "outro",
                                   "custeio", "investimento")),
             paste0("emendas_", names(funcoes_emendas)))

  out <- total |>
    dplyr::left_join(por_tipo,   by = c("cod_ibge", "ano")) |>
    dplyr::left_join(por_grupo,  by = c("cod_ibge", "ano")) |>
    dplyr::left_join(por_funcao, by = c("cod_ibge", "ano"))
  for (v in setdiff(todas, names(out))) out[[v]] <- 0
  out <- out |>
    dplyr::mutate(dplyr::across(dplyr::all_of(todas), ~ tidyr::replace_na(.x, 0)))

  valores <- c("emendas_total", todas)

  out |>
    dplyr::mutate(
      emendas_pct_custeio      = 100 * emendas_custeio / emendas_total,
      emendas_pct_investimento = 100 * emendas_investimento / emendas_total,
      emendas_pct_especial     = 100 * emendas_ind_especial / emendas_total
    ) |>
    dplyr::left_join(pop, by = c("cod_ibge", "ano")) |>
    dplyr::left_join(fatores, by = "ano") |>
    dplyr::mutate(
      dplyr::across(dplyr::all_of(valores),
                    list(def = ~ .x * fator, pc = ~ .x * fator / populacao),
                    .names = "{.col}_{.fn}")
    ) |>
    dplyr::rename_with(~ paste0(.x, "_corr"), dplyr::all_of(valores)) |>
    dplyr::select(-fator, -populacao)
}

# 5. Diagnóstico -------------------------------------------------------------------
diagnostico_emendas <- function(docs, emendas) {
  pagos <- emendas
  list(
    tipos_distintos   = sort(unique(docs$tipo_emenda)),
    classif_tipos     = dplyr::count(dplyr::distinct(pagos, tipo_emenda, tipo), tipo, tipo_emenda),
    grupos_distintos  = dplyr::count(pagos, cod_grupo, grupo, wt = valor_pago, name = "valor"),
    sem_municipio     = pagos |>
      dplyr::mutate(sem_mun = is.na(cod_ibge) | nchar(cod_ibge) != 7) |>
      dplyr::group_by(ano, sem_mun) |>
      dplyr::summarise(valor = sum(valor_pago, na.rm = TRUE), .groups = "drop") |>
      tidyr::pivot_wider(names_from = sem_mun, values_from = valor,
                         names_prefix = "sem_municipio_")
  )
}
