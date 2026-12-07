module Domain where

import Model

-- ============================================================================
-- Gestao de Produtos e Stock (Funcoes Puras e Recursao)
-- ============================================================================

-- Adiciona um produto ao inventario. Se ja existir com esse ID, atualiza os dados
adicionarProduto :: Produto -> [Produto] -> [Produto]
adicionarProduto novo [] = [novo]
adicionarProduto novo (p:resto)
    | prodId novo == prodId p = novo : resto
    | otherwise               = p : adicionarProduto novo resto

-- Procura um produto pelo seu ID usando Maybe para caso nao exista
procurarProduto :: ProdutoId -> [Produto] -> Maybe Produto
procurarProduto _ [] = Nothing
procurarProduto targetId (p:resto)
    | prodId p == targetId = Just p
    | otherwise            = procurarProduto targetId resto

-- Filtra os produtos de uma determinada categoria
produtosPorCategoria :: Categoria -> [Produto] -> [Produto]
produtosPorCategoria _ [] = []
produtosPorCategoria cat (p:resto)
    | prodCategoria p == cat = p : produtosPorCategoria cat resto
    | otherwise              = produtosPorCategoria cat resto

-- Lista de produtos que estao com stock em rutura ou baixo (<= limite)
produtosStockBaixo :: Quantidade -> [Produto] -> [Produto]
produtosStockBaixo _ [] = []
produtosStockBaixo limite (p:resto)
    | prodStock p <= limite = p : produtosStockBaixo limite resto
    | otherwise             = produtosStockBaixo limite resto

-- Conta recursivamente o numero total de produtos registados
totalProdutos :: [Produto] -> Int
totalProdutos [] = 0
totalProdutos (_:resto) = 1 + totalProdutos resto

-- Atualiza a quantidade em stock de um produto
atualizarStock :: ProdutoId -> Quantidade -> [Produto] -> [Produto]
atualizarStock _ _ [] = []
atualizarStock pid delta (p:resto)
    | prodId p == pid =
        let novoStock = if prodStock p + delta < 0 then 0 else prodStock p + delta
        in p { prodStock = novoStock } : resto
    | otherwise = p : atualizarStock pid delta resto


-- ============================================================================
-- Calculos de Encomendas e Totais
-- ============================================================================

-- Calcula o valor de um item (preco * quantidade). Devolve 0.0 se nao encontrar o produto
valorItem :: ItemEncomenda -> [Produto] -> Double
valorItem item prods =
    case procurarProduto (itemProdId item) prods of
        Just p  -> prodPreco p * fromIntegral (itemQtd item)
        Nothing -> 0.0

-- Calcula o valor total de uma lista de itens recursivamente
calcularTotalItens :: [ItemEncomenda] -> [Produto] -> Double
calcularTotalItens [] _ = 0.0
calcularTotalItens (item:resto) prods =
    valorItem item prods + calcularTotalItens resto prods

-- Calcula o custo total de uma encomenda
totalEncomenda :: Encomenda -> [Produto] -> Double
totalEncomenda enc prods = calcularTotalItens (encItens enc) prods

-- Aplica um desconto caso o total atinja um valor minimo (ex: 10% se total >= 100)
aplicarDesconto :: Double -> Double -> Double
aplicarDesconto percentagem total
    | total >= 100.0 = total - (total * (percentagem / 100.0))
    | otherwise      = total

-- Encontra recursivamente o produto mais caro de uma lista
produtoMaisCaro :: [Produto] -> Maybe Produto
produtoMaisCaro [] = Nothing
produtoMaisCaro [p] = Just p
produtoMaisCaro (p:resto) =
    case produtoMaisCaro resto of
        Nothing -> Just p
        Just outro ->
            if prodPreco p > prodPreco outro
                then Just p
                else Just outro


-- ============================================================================
-- Fase 2: Validacoes e Tratamento Explicito de Erros com Either
-- ============================================================================

-- Valida os dados de um produto antes de o aceitar no catalogo
validarProduto :: Produto -> Either ErroLoja Produto
validarProduto p
    | null (prodNome p) = Left NomeVazio
    | prodPreco p <= 0  = Left (PrecoInvalido (prodPreco p))
    | prodStock p < 0   = Left (QuantidadeInvalida (prodStock p))
    | otherwise         = Right p

-- Versao segura da procura que devolve um erro explicito se nao existir
procurarProdutoOuErro :: ProdutoId -> [Produto] -> Either ErroLoja Produto
procurarProdutoOuErro pid prods =
    case procurarProduto pid prods of
        Just p  -> Right p
        Nothing -> Left (ProdutoNaoEncontrado pid)

-- Retira stock de um produto, falhando se nao existir, quantidade <= 0 ou stock insuficiente
retirarStock :: ProdutoId -> Quantidade -> [Produto] -> Either ErroLoja [Produto]
retirarStock _ qtd _
    | qtd <= 0 = Left (QuantidadeInvalida qtd)
retirarStock pid _ [] = Left (ProdutoNaoEncontrado pid)
retirarStock pid qtd (p:resto)
    | prodId p == pid =
        if prodStock p >= qtd
            then Right (p { prodStock = prodStock p - qtd } : resto)
            else Left (StockInsuficiente pid qtd (prodStock p))
    | otherwise =
        case retirarStock pid qtd resto of
            Left err         -> Left err
            Right restoAtual -> Right (p : restoAtual)

-- Calcula o total de uma encomenda validando que nao esta vazia e que todos os produtos existem
totalEncomendaSeguro :: Encomenda -> [Produto] -> Either ErroLoja Double
totalEncomendaSeguro enc prods
    | null (encItens enc) = Left EncomendaVazia
    | otherwise           = somarSeguro (encItens enc)
  where
    somarSeguro [] = Right 0.0
    somarSeguro (item:resto)
        | itemQtd item <= 0 = Left (QuantidadeInvalida (itemQtd item))
        | otherwise =
            case procurarProdutoOuErro (itemProdId item) prods of
                Left err -> Left err
                Right p  ->
                    case somarSeguro resto of
                        Left err2   -> Left err2
                        Right total -> Right (prodPreco p * fromIntegral (itemQtd item) + total)

-- Processa todos os itens de uma encomenda e abate o stock respetivo
processarItens :: [ItemEncomenda] -> [Produto] -> Either ErroLoja [Produto]
processarItens [] prods = Right prods
processarItens (item:resto) prods =
    case retirarStock (itemProdId item) (itemQtd item) prods of
        Left err         -> Left err
        Right prodsAtual -> processarItens resto prodsAtual

-- Processa uma encomenda pendente: valida estado, abate stock e marca como Paga
processarEncomenda :: Encomenda -> [Produto] -> Either ErroLoja ([Produto], Encomenda)
processarEncomenda enc prods
    | encEstado enc /= Pendente = Left (EstadoInvalido (encEstado enc))
    | null (encItens enc)       = Left EncomendaVazia
    | otherwise =
        case processarItens (encItens enc) prods of
            Left err         -> Left err
            Right prodsNovos -> Right (prodsNovos, enc { encEstado = Paga })

-- Cancela uma encomenda (apenas se ainda nao tiver sido enviada ou cancelada)
cancelarEncomenda :: Encomenda -> Either ErroLoja Encomenda
cancelarEncomenda enc
    | encEstado enc == Enviada   = Left (EstadoInvalido Enviada)
    | encEstado enc == Cancelada = Left (EstadoInvalido Cancelada)
    | otherwise                  = Right (enc { encEstado = Cancelada })
