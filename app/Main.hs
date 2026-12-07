module Main where

import Model
import Domain
import Stats
import DataFixtures

main :: IO ()
main = do
    putStrLn "=== Sistema de Loja Online e Gestao de Stock (Fase 2) ==="
    putStrLn ""

    putStrLn "--- 1. Pipelines e Estatisticas (HOF, map, filter, fold) ---"
    putStrLn ("Produtos com stock disponivel: " ++ show (nomesEmStock produtosExemplo))
    putStrLn ("Total de unidades em armazem: " ++ show (totalUnidadesStock produtosExemplo))
    putStrLn ("Valor total do inventario: " ++ show (valorTotalInventario produtosExemplo) ++ " EUR")
    putStrLn ("Faturacao de encomendas pagas/enviadas: " ++ show (totalVendasEfetuadas encomendasExemplo produtosExemplo) ++ " EUR")

    putStrLn "\nTop 3 produtos mais caros:"
    print (map prodNome (topProdutosCaros 3 produtosExemplo))

    putStrLn "\nResumo por categoria (Categoria, Qtd Produtos, Valor Stock):"
    print (resumoPorCategoria produtosExemplo)

    putStrLn "\n--- 2. Transformacao de dados com HOF (10% desconto em Informatica) ---"
    let catalogoPromo = atualizarPrecosSe ((== Informatica) . prodCategoria) (descontoPercentual 10.0) produtosExemplo
    print (produtosPorCategoria Informatica catalogoPromo)

    putStrLn "\n--- 3. Processamento de Encomendas com Either (Casos Normais e Erros) ---"
    putStrLn "A processar Encomenda 1 (valida):"
    case processarEncomenda encomenda1 produtosExemplo of
        Right (novoStock, encPaga) -> do
            putStrLn ("Estado atualizado: " ++ show (encEstado encPaga))
            putStrLn ("Stock restante do Rato (101): " ++ show (fmap prodStock (procurarProduto 101 novoStock)))
        Left err ->
            putStrLn ("Erro: " ++ show err)

    putStrLn "\nA processar Encomenda sem stock suficiente (caso de erro):"
    print (processarEncomenda encomendaSemStock produtosExemplo)

    putStrLn "\nA processar Encomenda com produto inexistente (caso de erro):"
    print (processarEncomenda encomendaProdutoInexistente produtosExemplo)

    putStrLn "\nA processar Encomenda vazia (caso de erro):"
    print (processarEncomenda encomendaVazia produtosExemplo)
