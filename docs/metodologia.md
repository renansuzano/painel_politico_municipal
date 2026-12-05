# Notas metodológicas

Documento vivo: registrar aqui cada decisão tomada durante a construção.

## Escopo
O projeto cobre só o que o mape_municipios não oferece: variáveis políticas derivadas do prefeito, composição da Câmara em cadeiras, finanças de 2000 a 2012 harmonizadas com o SICONFI e emendas parlamentares por município, com a divisão entre custeio e investimento. O projeto é pessoal e independente do MAPE: nesta fase usa só as bases que ele mesmo coleta. Os demais temas (convênios, MUNIC, saúde, educação, assistência) poderão ser cruzados com o mape_municipios numa etapa posterior, pelas chaves `cod_ibge` e `ano`.

## Unidade e chaves
- Unidade: município (`cod_ibge`, 7 dígitos) × ano civil.
- Variáveis eleitorais municipais são medidas por mandato e repetidas nos quatro anos de governo. A eleição de 2000 define os anos de 2001 a 2004.
- Municípios criados no período entram a partir do primeiro mandato próprio.

## Prefeito (módulo 1)
- Fonte: `br_tse_eleicoes.resultados_candidato` (Base dos Dados). `id_municipio` já vem no código IBGE de 7 dígitos, e as siglas vêm atualizadas para o nome mais recente (PRB aparece como REPUBLICANOS, PPS como CIDADANIA etc.).
- Pleito = município × `ano` × `tipo_eleicao`. Eleições suplementares são identificadas por `tipo_eleicao` diferente de "eleicao ordinaria".
- Linhas duplicadas na base (ocorrem em 2000) são removidas.
- Vencedor: `resultado == "eleito"` no último turno do pleito. Pleitos sem eleito são eleições anuladas (o mais votado teve o registro indeferido) e o mandato é preenchido por eleição suplementar; entre a anulação e a suplementar o município tem prefeito interino e fica NA. Pleitos com mais de um eleito são excluídos e listados no diagnóstico.
- Mandato: a eleição ordinária do ano `t` elege o mandato `t+1` a `t+4`; a suplementar completa o mandato vigente na data da eleição.
- Painel anual: em cada ano vale o prefeito em exercício em 1º de julho. Eleito em suplementar entra na data da eleição (a posse real é algumas semanas depois).
- Percentuais de voto calculados sobre a soma dos votos dados a candidatos no turno decisivo (proxy de votos válidos).
- Pessoa entre eleições: compara o título de eleitor quando as duas eleições o têm; senão, o nome normalizado (sem acentos, maiúsculas). O título vem vazio em 2000.
- `reeleito` e `segundo_mandato`: o prefeito é a mesma pessoa do governo imediatamente anterior (inclui quem assumiu por suplementar, que conta como primeiro mandato).
- Presidente: tabela própria (`data/external/presidentes.csv`), referência em 1º de julho. Em 2016 vale Temer (interino desde maio). Bolsonaro sem partido em 2020-2021: alinhamento por partido fica NA; por bloco, direita.
- Governador: eleito no último turno da eleição geral; trocas no meio do mandato (renúncia, cassação) não são captadas.
- Ano 2000 (mandato 1997-2000) fica sem dados de prefeito: a Base dos Dados tem a eleição de 1996 só parcialmente.
- Fonte: Bolognesi, Ribeiro e Codato (2023), "Uma nova classificação ideológica dos partidos políticos brasileiros", DADOS 66(2), Tabela 1 (médias de survey com especialistas, UFPR/ABCP, 2018).
- Cortes do artigo (p. 16): extrema-esquerda 0–1,5; esquerda 1,51–3; centro-esquerda 3,01–4,49; centro 4,5–5,5; centro-direita 5,51–7; direita 7,01–8,5; extrema-direita 8,51–10.
- Três blocos: extrema-esquerda, esquerda e centro-esquerda → esquerda; centro → centro; centro-direita, direita e extrema-direita → direita.
- Resultado: esquerda = PSTU, PCO, PCB, PSOL, PCdoB, PT, PDT, PSB; centro = Rede, PPS/Cidadania, PV; todo o resto é direita, incluindo MDB (7,01), PSD e PSDB.
- Siglas históricas herdam a nota do partido sucessor (PMDB → MDB, PFL → DEM, PPB → Progressistas etc.); cada caso está anotado em `classificacao_bolognesi.csv`.
- Sem nota no artigo: União Brasil e PRD recebem bloco direita (os partidos de origem são todos de direita); PAN herda do PTB e PST e PGT herdam do PR (partidos que os incorporaram); PSN e UP ficam sem classificação.
- Limitação: a classificação é de 2018 e é aplicada a 2000–2024. O caso mais sensível é o MDB, que o próprio artigo (nota 7) registra como centro na maior parte da literatura anterior. Prever teste de robustez com o MDB como centro antes de 2016.
- Ambiguidade de sigla: "PL" designa o partido antigo (até 2006) e o ex-PR (2019 em diante). Tratar pelo ano da eleição.
- Eleições suplementares: vale o prefeito que de fato governou, com flag.
- Eleições apertadas (RDD): `margem_esquerda` compara o candidato de esquerda e o adversário de fora da esquerda mais votados. Usa o segundo turno quando houve; senão, o primeiro. Só existe nos municípios em que a disputa principal foi esquerda × não esquerda (`disputa_esq_naoesq` = 1). Variante a testar: margem esquerda × direita, excluindo o centro.
- Ciclo do mandato: `segundo_mandato` identifica o prefeito que não pode concorrer de novo; `ano_mandato` e `ano_eleitoral` controlam o ciclo político-orçamentário.
- Alinhamento: calculado por ano, porque presidente e governador mudam no meio do mandato municipal (posse em janeiro de 2003, 2007, 2011...).

## Câmara (módulo 2)
- Fontes: `resultados_candidato` (vereadores com resultado "eleito", "eleito por qp" ou "eleito por media"; a nomenclatura muda em 2012), `partidos` (coligações para prefeito) e `vagas` (conferência do número de cadeiras). Só eleições ordinárias; linhas duplicadas removidas.
- Legislatura: a eleição de `t` forma a Câmara de `t+1` a `t+4`. Ano 2000 (legislatura 1997-2000) fica sem dados.
- Coligação do prefeito: partidos com o mesmo `sequencial_coligacao` do partido vencedor no 1º turno. Partido isolado sem sequencial (2004 e 2008) forma coligação de um partido só. Em 2024, partidos de federação aparecem individualmente na coligação. Siglas cruzadas na forma normalizada ("PC do B" = "PCDOB").
- Dados de coligação de 2000 estão muito incompletos na Base dos Dados (993 linhas, contra cerca de 54 mil em 2004): variáveis de coligação ficam NA no mandato 2001-2004.
- Relação prefeito × Câmara calculada por ano, com o prefeito em exercício (inclui quem assumiu por suplementar, com a coligação da suplementar).
- Oposição = 1 − cadeiras da coligação do prefeito. Partidos que aderem à base depois da eleição não são captados.
- Lacunas da Base dos Dados (ficam NA, verificadas em nov/2026):
  - a tabela `partidos` não traz eleições suplementares: nos anos em que governa um prefeito eleito em suplementar, as variáveis de coligação, base e oposição ficam NA (a parcela de cadeiras do partido do prefeito é calculada normalmente);
  - em 2008 (56 pleitos) e 2012 (118 pleitos), o partido vencedor não aparece na tabela `partidos` do município (13 municípios estão ausentes da tabela; nos demais, falta só o partido);
  - 55 municípios não têm nenhum registro de vereador em 2024, concentrados na BA (17), PE (8), PA (7) e MA (6); nenhum no RJ.
- Composição na eleição, sem migração partidária posterior.
- Número efetivo de partidos: Laakso e Taagepera (1979).
- Renovação: a identificação do mesmo vereador entre eleições é o ponto frágil (CPF ou título quando disponível; senão, nome + município com checagem manual de uma amostra).
- O tamanho das Câmaras mudou por regra legal (Resolução TSE de 2004 e EC 58/2009); controlar por `n_cadeiras`.

## Finanças (módulo 3)
- Fonte: `br_me_siconfi` (Base dos Dados), que já harmoniza o FINBRA (até 2012) e o SICONFI (2013 em diante) na coluna `id_conta_bd`. Não foi preciso montar tabela de correspondência própria: as contas usadas têm o mesmo código antes e depois de 2013 (conferido no Rio de Janeiro, 2012 × 2013).
- Receitas: estágio "Receitas Brutas Realizadas" (receita bruta). As deduções mudam de lugar em 2013 (de linha dentro da receita para estágio próprio), por isso não são descontadas.
- FPM: código `1.1.7.1.1.51`. Até 2012 vem só o total (`.00.00`); de 2013 a 2021 vem em partes (cota mensal e cotas extras de 1%); desde 2022, total e partes. Regra: usa o total quando existe; senão, soma as partes.
- Despesas: estágio "Despesas Empenhadas", o único disponível antes de 2013. Por natureza: pessoal (2.3.1) e investimentos (2.4.4); despesa total = correntes (2.3.0) + capital (2.4.0). Por função: 3.01 a 3.28; o total por função é a soma das funções (a linha 3.00.000 some em 2013).
- Função sem registro num ano em que o município declarou outras funções vale zero. Município sem declaração fica NA (`flag_sem_declaracao`).
- Deflação: IPCA (pacote deflateBR), julho de cada ano como referência, valores em reais de dezembro de 2024.
- Outliers: receita corrente per capita fora de [0,2; 5] × a mediana do ano (`flag_outlier`); não são removidos, só marcados.
- Em 2002-2003 a Base dos Dados traz as despesas por função sem `id_conta_bd`, só com o nome da função; o nome é traduzido para o código (Saúde → 3.10 etc.), e essas linhas só são usadas em município-ano sem linhas codificadas. A classificação funcional atual (Portaria 42/1999) passou a valer para os municípios em 2002. Em 2000-2001 os registros seguem a classificação anterior (funções agregadas como "Saúde e Saneamento" e "Educação e Cultura"), não comparável: as variáveis de despesa por função ficam NA nesses dois anos; receitas, pessoal e investimento valem para todo o período.
- Teste da quebra de 2013: as medianas de receita e despesa por função variam de 2012 para 2013 no mesmo ritmo dos outros anos. Pessoal (+4,7 p.p.) e investimento (−4,2 p.p.) variam mais, mas 2013 é o primeiro ano de mandato, e 2009 mostra o mesmo padrão (+4,8 e −4,3): é ciclo político-orçamentário, não quebra contábil.


## Emendas parlamentares (módulo 4)
- Fonte: Portal da Transparência (CGU), arquivo "Emendas parlamentares por Documentos de Despesa" (atualização diária). Download manual dos arquivos anuais para `data/raw/emendas/`. Dicionário: https://portaldatransparencia.gov.br/dicionario-de-dados/emendas-parlamentares-por-documento
- Por que este arquivo e não o "Emendas parlamentares" (por emenda): só o arquivo por documento traz o grupo de despesa, a modalidade de aplicação e o código IBGE do município de aplicação do recurso. O arquivo por emenda não tem o grupo de despesa (conferido no dicionário em dez/2026).
- Valor usado: **valor pago** nos documentos da fase "Pagamento". O ano é o da data do documento (quando o recurso sai da União), não o ano da emenda. Empenhos não são somados, para não contar o mesmo recurso duas vezes.
- Município: "Código IBGE do Município de Aplicação do Recurso". Recursos sem município (localidade estadual, regional ou nacional) ficam fora do painel; o valor excluído por ano é registrado em `output/diagnostico_emendas.txt`. O município de aplicação pode diferir do município do favorecido (ex.: pagamento a um fundo estadual aplicado num município).
- Custeio × investimento: pelo código do grupo de despesa. Grupo 3 (outras despesas correntes) = custeio; grupo 4 (investimentos) = investimento; grupos 1, 2, 5 e 6 = outro.
- Tipo de emenda: classificado por texto a partir do campo "Tipo de Emenda" (individual — transferência especial; individual — finalidade definida; bancada; comissão; relator). Conferir no diagnóstico os rótulos distintos do Portal a cada nova carga.
- Regra relevante para a interpretação: nas transferências especiais ("emendas Pix", EC 105/2019, a partir de 2020), ao menos 70% devem ir para despesas de capital.
- Cobertura: a partir dos anos disponíveis no Portal (emendas individuais impositivas desde 2015; transferências especiais desde 2020; comissão e relator nos anos em que existiram). Não cobre 2000-2014.
- Valores em reais correntes (`_corr`), constantes de dez/2024 pelo IPCA (`_def`) e per capita constantes (`_pc`), como no módulo 3.
- Complemento: o perfil geral de gasto do município (despesa corrente × de capital, investimento) já está no módulo 3, desde 2000. O módulo 4 mostra só a parte que chega por emendas.
- Pendente: partido dos autores (Câmara dos Deputados e Senado) para medir o alinhamento entre prefeito e parlamentares; conferir se o mape_municipios já traz emendas, para não duplicar.

## Pendências
- [ ] Confirmar no dicionário do mape_municipios que as variáveis dos módulos 1 e 2 não existem lá
- [ ] Decidir se o SICONFI 2013+ é lido do MAPE ou recoletado
- [ ] Licença dos dados e do código
- [ ] Forma de citação
