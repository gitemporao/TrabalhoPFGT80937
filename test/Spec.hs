module Main where

import Control.Monad (unless)
import System.Exit (exitFailure)
import Model
import Domain
import Stats
import DataFixtures

-- Mostra o resultado de um teste e devolve se passou
verificar :: String -> Bool -> IO Bool
verificar nomeTeste condicao = do
    putStrLn ((if condicao then "[OK] " else "[ERRO] ") ++ nomeTeste)
    return condicao

main :: IO ()
main = do
    putStrLn "=== Testes da Fase 1 e Fase 2 ==="
    resultados <- sequence testes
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
        (abs (totalVendasEfetuadas encomendasExemplo produtosExemplo - 75.0) < 0.001)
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
