module Stats where

import Data.Maybe (mapMaybe)

import Model

-- ============================================================================
-- Funcoes de Ordem Superior (HOF)
-- ============================================================================

-- Filtra produtos usando um predicado generico passado por parametro
filtrarProdutos :: (Produto -> Bool) -> [Produto] -> [Produto]
filtrarProdutos = filter

-- Aplica uma funcao de transformacao de preco a todos os produtos
aplicarAjustePreco :: (Preco -> Preco) -> [Produto] -> [Produto]
aplicarAjustePreco f = map (\p -> p { prodPreco = f (prodPreco p) })

-- Devolve uma funcao que aplica uma percentagem de desconto a um preco
descontoPercentual :: Double -> (Preco -> Preco)
descontoPercentual perc preco = preco * (1.0 - perc / 100.0)

-- Aplica um ajuste de preco apenas aos produtos que satisfazem uma condicao
atualizarPrecosSe :: (Produto -> Bool) -> (Preco -> Preco) -> [Produto] -> [Produto]
atualizarPrecosSe condicao f =
    map (\p -> if condicao p then p { prodPreco = f (prodPreco p) } else p)

-- Ordenacao generica (insertion sort) com funcao de comparacao passada por parametro
ordenarPor :: (a -> a -> Bool) -> [a] -> [a]
ordenarPor _ [] = []
ordenarPor cmp (x:xs) = inserirOrdenado x (ordenarPor cmp xs)
  where
    inserirOrdenado e [] = [e]
    inserirOrdenado e (y:ys)
        | cmp e y   = e : y : ys
        | otherwise = y : inserirOrdenado e ys


-- ============================================================================
-- Pipelines com map, filter, folds e composicao (.)
-- ============================================================================

-- Nomes dos produtos disponiveis em stock (stock > 0)
nomesEmStock :: [Produto] -> [Nome]
nomesEmStock = map prodNome . filter ((> 0) . prodStock)

-- Nomes dos produtos de uma categoria cujo preco e menor ou igual ao limite
nomesAcessiveis :: Categoria -> Preco -> [Produto] -> [Nome]
nomesAcessiveis cat limite =
    map prodNome . filter (\p -> prodCategoria p == cat && prodPreco p <= limite)

-- Valor monetario total do inventario em armazem (soma de preco * stock)
valorTotalInventario :: [Produto] -> Double
valorTotalInventario =
    foldl (+) 0.0 . map (\p -> prodPreco p * fromIntegral (prodStock p))

-- Valor total em stock apenas para uma categoria especifica
valorInventarioCategoria :: Categoria -> [Produto] -> Double
valorInventarioCategoria cat =
    valorTotalInventario . filter ((== cat) . prodCategoria)

-- Quantidade total de unidades fisicas em armazem
totalUnidadesStock :: [Produto] -> Int
totalUnidadesStock = foldl (\acc p -> acc + prodStock p) 0

-- Faturacao total de encomendas ja pagas ou enviadas.
-- Soma os valores pagos, por isso nao depende dos precos atuais do catalogo
totalVendasEfetuadas :: [Encomenda] -> Double
totalVendasEfetuadas =
    foldl (+) 0.0
    . mapMaybe encValorPago
    . filter (\e -> encEstado e == Paga || encEstado e == Enviada)

-- Encomendas de um cliente especifico filtradas por estado
encomendasClienteEstado :: Nome -> EstadoEncomenda -> [Encomenda] -> [Encomenda]
encomendasClienteEstado cliente est =
    filter (\e -> encCliente e == cliente && encEstado e == est)

-- Devolve os N produtos mais caros usando ordenacao + composicao
topProdutosCaros :: Int -> [Produto] -> [Produto]
topProdutosCaros n =
    take n . ordenarPor (\a b -> prodPreco a >= prodPreco b)

-- Resumo por categoria: (Categoria, numero de produtos, valor total em stock)
-- Percorre todas as categorias via Enum/Bounded, sem as listar a mao
resumoPorCategoria :: [Produto] -> [(Categoria, Int, Double)]
resumoPorCategoria prods =
    map resumoCat [minBound .. maxBound]
  where
    resumoCat cat =
        let daCat = filter ((== cat) . prodCategoria) prods
        in (cat, length daCat, valorTotalInventario daCat)
