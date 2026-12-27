module Main where

import Control.Monad (unless)
import Data.List (isInfixOf)
import System.Directory (createDirectoryIfMissing, getTemporaryDirectory, removeDirectoryRecursive)
import System.Exit (exitFailure)

import Model
import Domain
import Stats
import DataFixtures
import Parsing
import Relatorios
import Comandos
import Persistencia

-- Mostra o resultado de um teste e devolve se passou
verificar :: String -> Bool -> IO Bool
verificar nomeTeste condicao = do
    putStrLn ((if condicao then "[OK] " else "[ERRO] ") ++ nomeTeste)
    return condicao

-- Versao para testes que precisam de IO (leitura/escrita de ficheiros)
verificarIO :: String -> IO Bool -> IO Bool
verificarIO nomeTeste acao = acao >>= verificar nomeTeste

lojaExemplo :: Loja
lojaExemplo = Loja produtosExemplo encomendasExemplo

-- Stock de um produto numa loja (para verificar efeitos das operacoes)
stockDe :: ProdutoId -> Loja -> Maybe Quantidade
stockDe pid = fmap prodStock . procurarProduto pid . lojaProdutos

-- Executa uma operacao e devolve apenas a loja resultante
depoisDe :: Operacao -> Loja -> Either ErroLoja Loja
depoisDe op = fmap fst . executar op

main :: IO ()
main = do
    putStrLn "=== Testes da Loja Online (Fases 1, 2 e 3) ==="
    resultados <- sequence (testes ++ testesFase3 ++ testesFicheiros)
    let falhas = length (filter not resultados)
    putStrLn (show (length resultados - falhas) ++ "/" ++ show (length resultados) ++ " testes passaram.")
    -- Termina com codigo de erro para que `cabal test` falhe se algum teste falhar
    unless (falhas == 0) exitFailure

testes :: [IO Bool]
testes =
    [
    -- Casos normais (Fase 1)
      verificar "Contagem de produtos" (totalProdutos produtosExemplo == 6)
    , verificar "Procura de produto existente"
        (fmap prodNome (procurarProduto 101 produtosExemplo) == Just "Rato Sem Fios")
    , verificar "Filtragem por categoria Informatica"
        (totalProdutos (produtosPorCategoria Informatica produtosExemplo) == 3)
    , verificar "Calculo do total da encomenda 1"
        (abs (totalEncomenda encomenda1 produtosExemplo - 130.0) < 0.001)
    , verificar "Aplicacao de desconto (>= 100 EUR)"
        (abs (aplicarDesconto 10.0 130.0 - 117.0) < 0.001)

    -- Casos limite (Fase 1 + Fase 2)
    , verificar "Desconto exatamente nos 100.0 EUR"
        (abs (aplicarDesconto 10.0 100.0 - 90.0) < 0.001)
    , verificar "Sem desconto abaixo de 100.0 EUR (99.9)"
        (abs (aplicarDesconto 10.0 99.9 - 99.9) < 0.001)
    , verificar "Produto mais caro de lista vazia da Nothing"
        (produtoMaisCaro [] == Nothing)
    , verificar "Nomes em stock exclui produto com stock 0"
        (length (nomesEmStock produtosExemplo) == 5)

    -- HOF e Pipelines (Fase 2)
    , verificar "Valor total do inventario"
        -- 25*15 + 80*5 + 30*2 + 22.5*12 + 35*1 + 150*0 = 375 + 400 + 60 + 270 + 35 = 1140.0
        (abs (valorTotalInventario produtosExemplo - 1140.0) < 0.001)
    , verificar "Total de unidades em stock"
        (totalUnidadesStock produtosExemplo == 35)
    , verificar "Faturacao de encomendas pagas/enviadas (45 + 30 = 75)"
        (abs (totalVendasEfetuadas encomendasExemplo - 75.0) < 0.001)
    , verificar "Top 2 produtos mais caros comeca no Monitor (150.0)"
        (map prodId (topProdutosCaros 2 produtosExemplo) == [106, 102])
    , verificar "Aplicar promocao de 20% na categoria Livros"
        (let promo = atualizarPrecosSe ((== Livros) . prodCategoria) (descontoPercentual 20.0) produtosExemplo
         in fmap prodPreco (procurarProduto 104 promo) == Just 18.0)

    -- Tratamento de erros com Either (Fase 2)
    , verificar "Validar produto valido"
        (let pValido = Produto 101 "Rato Sem Fios" Informatica 25.0 15
         in validarProduto pValido == Right pValido)
    , verificar "Validar produto com nome vazio falha"
        (validarProduto produtoNomeVazio == Left NomeVazio)
    , verificar "Validar produto com preco negativo falha"
        (validarProduto produtoPrecoInvalido == Left (PrecoInvalido (-5.0)))
    , verificar "Validar produto com stock negativo falha"
        (validarProduto produtoStockNegativo == Left (QuantidadeInvalida (-2)))

    , verificar "Processar encomenda valida abate stock e muda estado para Paga"
        (case processarEncomenda encomenda1 produtosExemplo of
            Right (prodsNovos, encAtual) ->
                encEstado encAtual == Paga &&
                fmap prodStock (procurarProduto 101 prodsNovos) == Just 13 &&
                fmap prodStock (procurarProduto 102 prodsNovos) == Just 4
            Left _ -> False)

    , verificar "Processar encomenda sem stock suficiente devolve Left StockInsuficiente"
        (processarEncomenda encomendaSemStock produtosExemplo == Left (StockInsuficiente 105 3 1))

    , verificar "Processar encomenda com produto inexistente devolve Left ProdutoNaoEncontrado"
        (processarEncomenda encomendaProdutoInexistente produtosExemplo == Left (ProdutoNaoEncontrado 999))

    , verificar "Processar encomenda vazia devolve Left EncomendaVazia"
        (processarEncomenda encomendaVazia produtosExemplo == Left EncomendaVazia)

    , verificar "Processar encomenda ja Paga devolve Left EstadoInvalido"
        (processarEncomenda encomenda2 produtosExemplo == Left (EstadoInvalido Paga))

    , verificar "Cancelar encomenda ja Enviada devolve Left EstadoInvalido"
        (cancelarEncomenda encomenda3 == Left (EstadoInvalido Enviada))

    ]

-- ============================================================================
-- Fase 3: parsing, operacoes de alto nivel, comandos e relatorios (puros)
-- ============================================================================

testesFase3 :: [IO Bool]
testesFase3 =
    -- Parsing de valores e linhas
    [ verificar "separarPor mantem campos vazios"
        (separarPor ';' "a;b;;c" == ["a", "b", "", "c"])
    , verificar "parseProduto le uma linha valida (com espacos)"
        (parseProduto " 101 ; Rato Sem Fios ; Informatica ; 25.0 ; 15 "
            == Right (Produto 101 "Rato Sem Fios" Informatica 25.0 15))
    , verificar "parseProduto aceita categoria sem distinguir maiusculas"
        (fmap prodCategoria (parseProduto "1;Livro;LIVROS;10;1") == Right Livros)
    , verificar "parseProduto rejeita categoria desconhecida"
        (parseProduto "1;Sapato;Sapatos;10;1" == Left (ValorDesconhecido "categoria" "Sapatos"))
    , verificar "parseProduto rejeita numero errado de campos"
        (parseProduto "1;Livro;Livros;10" == Left (NumeroCamposErrado 5 4))
    , verificar "parseProduto rejeita preco que nao e numero"
        (parseProduto "1;Teclado;Informatica;oitenta;5" == Left (CampoInvalido "preco" "oitenta"))
    , verificar "parseProduto aplica as validacoes do dominio (preco negativo)"
        (parseProduto "1;Cabo;Informatica;-1.0;5" == Left (DadosInvalidos (PrecoInvalido (-1.0))))
    , verificar "parseItens le lista de itens"
        (parseItens "101x2, 102x1" == Right [ItemEncomenda 101 2, ItemEncomenda 102 1])
    , verificar "parseItens de texto vazio da lista vazia"
        (parseItens "" == Right [])
    , verificar "parseItens rejeita quantidade 0"
        (parseItens "101x0" == Left (DadosInvalidos (QuantidadeInvalida 0)))
    , verificar "parseEncomenda le uma linha valida"
        (parseEncomenda "7;Ana Costa;enviada;105x1;35.0"
            == Right (Encomenda 7 "Ana Costa" [ItemEncomenda 105 1] Enviada (Just 35.0)))
    , verificar "parseEncomenda rejeita estado desconhecido"
        (parseEncomenda "7;Ana;Perdida;105x1;" == Left (ValorDesconhecido "estado" "Perdida"))

    -- Parsing de ficheiros completos
    , verificar "parseProdutos ignora comentarios e linhas vazias e indica a linha do erro"
        (let conteudo = "# cabecalho\n101;A;Casa;1.0;1\n\n102;B;Casa;x;1\n101;C;Casa;2.0;2\n"
         in parseProdutos conteudo
                == ( [Produto 101 "A" Casa 1.0 1]
                   , [ErroLinha 4 "102;B;Casa;x;1" (CampoInvalido "preco" "x"), ErroLinha 5 "101;C;Casa;2.0;2" (IdRepetido 101)] ))
    , verificar "Escrever e voltar a ler produtos devolve os mesmos dados"
        (parseProdutos (produtosParaTexto [] produtosExemplo) == (produtosExemplo, []))
    , verificar "Escrever e voltar a ler encomendas devolve os mesmos dados"
        (parseEncomendas (encomendasParaTexto [] encomendasExemplo) == (encomendasExemplo, []))

    -- Operacoes de dominio da Fase 3
    , verificar "inserirProdutoNovo rejeita id repetido"
        (inserirProdutoNovo (Produto 101 "Outro" Casa 1.0 1) produtosExemplo == Left (ProdutoDuplicado 101))
    , verificar "inserirProdutoNovo valida o produto"
        (inserirProdutoNovo produtoNomeVazio produtosExemplo == Left NomeVazio)
    , verificar "reporStock aumenta o stock (Monitor 0 -> 5)"
        (fmap (fmap prodStock . procurarProduto 106) (reporStock 106 5 produtosExemplo) == Right (Just 5))
    , verificar "reporStock rejeita quantidade 0 e produto inexistente"
        (reporStock 101 0 produtosExemplo == Left (QuantidadeInvalida 0)
            && reporStock 999 1 produtosExemplo == Left (ProdutoNaoEncontrado 999))
    , verificar "proximoIdEncomenda (exemplo = 4, lista vazia = 1)"
        (proximoIdEncomenda encomendasExemplo == 4 && proximoIdEncomenda [] == 1)
    , verificar "criarEncomenda rejeita encomenda vazia e cliente vazio"
        (criarEncomenda 9 "Ana" [] produtosExemplo == Left EncomendaVazia
            && criarEncomenda 9 "" [ItemEncomenda 101 1] produtosExemplo == Left NomeVazio)
    , verificar "enviarEncomenda so aceita encomendas pagas"
        (enviarEncomenda encomenda1 == Left (EstadoInvalido Pendente)
            && fmap encEstado (enviarEncomenda encomenda2) == Right Enviada)
    , verificar "Cancelar encomenda paga devolve o stock (Livro 12 -> 14)"
        (fmap (fmap prodStock . procurarProduto 104 . fst) (cancelarEncomendaComStock encomenda2 produtosExemplo)
            == Right (Just 14))

    -- Interpretacao de comandos
    , verificar "interpretar 'repor 101 5'"
        (interpretar "repor 101 5" == Right (Executar (Repor 101 5)))
    , verificar "interpretar ignora maiusculas no nome do comando"
        (interpretar "PRODUTOS" == Right (Executar ListarProdutos))
    , verificar "interpretar encomenda com cliente com espacos"
        (interpretar "encomenda Rita Lopes;104x1,108x2"
            == Right (Executar (NovaEncomenda "Rita Lopes" [ItemEncomenda 104 1, ItemEncomenda 108 2])))
    , verificar "interpretar rejeita comando desconhecido e argumentos invalidos"
        (all (either (const True) (const False))
             (map interpretar ["voar", "repor 101", "repor abc 2", "promocao Livros 150", "categoria Sapatos"]))

    -- Execucao de comandos (estado da loja)
    , verificar "executar Processar paga a encomenda e abate o stock"
        (case depoisDe (Processar 1) lojaExemplo of
            Right loja -> stockDe 101 loja == Just 13
                          && fmap encEstado (procurarEncomenda 1 (lojaEncomendas loja)) == Right Paga
            Left _     -> False)
    , verificar "executar Processar de encomenda inexistente da erro"
        (depoisDe (Processar 99) lojaExemplo == Left (EncomendaNaoEncontrada 99))
    , verificar "Fluxo completo: criar, processar e enviar nova encomenda"
        (let resultado = depoisDe (NovaEncomenda "Rita" [ItemEncomenda 104 3]) lojaExemplo
                           >>= depoisDe (Processar 4)
                           >>= depoisDe (Enviar 4)
         in fmap (stockDe 104) resultado == Right (Just 9)
            && fmap (fmap encEstado . procurarEncomenda 4 . lojaEncomendas) resultado == Right (Right Enviada))
    , verificar "Erro numa operacao nao altera a loja (stock insuficiente)"
        (depoisDe (Processar 1) (Loja (atualizarStock 101 (-14) produtosExemplo) encomendasExemplo)
            == Left (StockInsuficiente 101 2 1))
    , verificar "executar Promocao altera apenas a categoria indicada"
        (fmap (map prodPreco . lojaProdutos) (depoisDe (Promocao Livros 20) lojaExemplo)
            == Right [25.0, 80.0, 30.0, 18.0, 35.0, 150.0])

    -- Valor pago: a faturacao nao depende dos precos atuais
    , verificar "Promocao nao altera a faturacao de encomendas ja pagas"
        (fmap (totalVendasEfetuadas . lojaEncomendas) (depoisDe (Promocao Livros 50) lojaExemplo) == Right 75.0)
    , verificar "Processar fixa o valor pago ao preco do momento (com promocao anterior)"
        (let resultado = depoisDe (Promocao Informatica 50) lojaExemplo
                           >>= depoisDe (Processar 1)
                           >>= depoisDe (Promocao Informatica 50)
         in (resultado >>= fmap encValorPago . procurarEncomenda 1 . lojaEncomendas) == Right (Just 65.0))
    , verificar "parseEncomenda exige valor pago coerente com o estado"
        (map parseEncomenda ["1;Ana;Paga;101x1;", "1;Ana;Pendente;101x1;25.0", "1;Ana;Enviada;101x1;NaN"]
            == map (Left . CampoInvalido "valor pago") ["", "25.0", "NaN"])

    -- Numeros fora dos limites
    , verificar "Precos NaN e infinitos sao rejeitados"
        (all (either (const True) (const False) . parseProduto)
             ["1;A;Casa;NaN;1", "1;A;Casa;Infinity;1", "1;A;Casa;1e400;1"])
    , verificar "Promocao com percentagem NaN e rejeitada"
        (either (const True) (const False) (interpretar "promocao casa NaN"))
    , verificar "Inteiros demasiado grandes sao rejeitados em vez de darem a volta"
        (all (either (const True) (const False) . interpretar)
             ["repor 101 18446744073709551617", "repor 102 9223372036854775807"])

    -- Relatorios
    , verificar "formatarPreco usa duas casas decimais"
        (formatarPreco 22.5 == "22.50 EUR")
    , verificar "Relatorio inclui faturacao e valor do inventario"
        (let r = relatorioCompleto lojaExemplo
         in "Faturacao (pagas + enviadas): 75.00 EUR" `isInfixOf` r
            && "Valor do inventario:   1140.00 EUR" `isInfixOf` r)
    ]


-- ============================================================================
-- Fase 3: leitura e escrita de ficheiros (IO)
-- ============================================================================

testesFicheiros :: [IO Bool]
testesFicheiros =
    [ verificarIO "Carregar data/ sem avisos" $ do
        r <- carregarLoja "data"
        return (either (const False) (\(loja, rej) -> null (avisosLeitura "data" rej) && length (lojaProdutos loja) == 8) r)
    , verificarIO "Carregar data/exemplo-erros/ guarda as linhas validas e avisa das invalidas" $ do
        r <- carregarLoja "data/exemplo-erros"
        return (either (const False) (\(loja, rej) -> length (lojaProdutos loja) == 2 && length (avisosLeitura "data" rej) == 9) r)
    , verificarIO "Carregar pasta inexistente devolve erro (sem excecao)" $ do
        r <- carregarLoja "pasta/que/nao/existe"
        return (either (const True) (const False) r)
    , verificarIO "Guardar e voltar a carregar devolve a mesma loja" $ do
        tmp <- getTemporaryDirectory
        let dir = tmp ++ "/loja-teste"
        createDirectoryIfMissing True dir
        _ <- guardarLoja dir (Rejeitadas [] []) lojaExemplo
        r <- carregarLoja dir
        removeDirectoryRecursive dir
        return (r == Right (lojaExemplo, Rejeitadas [] []))
    , verificarIO "Guardar mantem as linhas rejeitadas na leitura" $ do
        tmp <- getTemporaryDirectory
        let dir = tmp ++ "/loja-teste-rejeitadas"
            textos (Rejeitadas ps es) = (map erroTexto ps, map erroTexto es)
        createDirectoryIfMissing True dir
        original <- carregarLoja "data/exemplo-erros"
        _ <- either (return . Left) (\(loja, rej) -> guardarLoja dir rej loja) original
        relida <- carregarLoja dir
        removeDirectoryRecursive dir
        return (either (const False) (not . null . fst . textos . snd) original
                && fmap (fmap textos) relida == fmap (fmap textos) original)
    ]
