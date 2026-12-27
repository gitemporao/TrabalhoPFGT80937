module Domain where

import Control.Monad (foldM)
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

-- Maior valor aceite em precos e quantidades (exclui Infinity e evita overflow de Int)
valorMaximo :: Num a => a
valorMaximo = 1000000000

-- Um preco valido e positivo e finito. Escrito pela positiva para rejeitar tambem NaN,
-- porque qualquer comparacao com NaN da False
precoValido :: Preco -> Bool
precoValido preco = preco > 0 && preco <= valorMaximo

-- Uma percentagem de desconto valida esta estritamente entre 0 e 100
percentagemValida :: Double -> Bool
percentagemValida perc = perc > 0 && perc < 100

-- Valida os dados de um produto antes de o aceitar no catalogo
validarProduto :: Produto -> Either ErroLoja Produto
validarProduto p
    | null (prodNome p) = Left NomeVazio
    | not (precoValido (prodPreco p)) = Left (PrecoInvalido (prodPreco p))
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
    | otherwise = fmap (p :) (retirarStock pid qtd resto)

-- Calcula o total de uma encomenda validando que nao esta vazia e que todos os produtos existem
-- (traverse valida cada item em sequencia e para no primeiro erro)
totalEncomendaSeguro :: Encomenda -> [Produto] -> Either ErroLoja Double
totalEncomendaSeguro enc prods
    | null (encItens enc) = Left EncomendaVazia
    | otherwise           = fmap sum (traverse valorItemSeguro (encItens enc))
  where
    valorItemSeguro item
        | itemQtd item <= 0 = Left (QuantidadeInvalida (itemQtd item))
        | otherwise = do
            p <- procurarProdutoOuErro (itemProdId item) prods
            return (prodPreco p * fromIntegral (itemQtd item))

-- Processa todos os itens de uma encomenda e abate o stock respetivo
-- (foldM encadeia retirarStock no monad Either, parando no primeiro erro)
processarItens :: [ItemEncomenda] -> [Produto] -> Either ErroLoja [Produto]
processarItens itens prods =
    foldM (\stock item -> retirarStock (itemProdId item) (itemQtd item) stock) prods itens

-- Processa uma encomenda pendente: valida estado, abate stock, marca como Paga
-- e fixa o valor pago (alteracoes de preco posteriores nao o afetam)
processarEncomenda :: Encomenda -> [Produto] -> Either ErroLoja ([Produto], Encomenda)
processarEncomenda enc prods
    | encEstado enc /= Pendente = Left (EstadoInvalido (encEstado enc))
    | null (encItens enc)       = Left EncomendaVazia
    | otherwise = do
        prodsNovos <- processarItens (encItens enc) prods
        total      <- totalEncomendaSeguro enc prods
        return (prodsNovos, enc { encEstado = Paga, encValorPago = Just total })

-- Valor de uma encomenda: o valor pago, ou o total a precos atuais se ainda nao foi paga
valorEncomenda :: Encomenda -> [Produto] -> Either ErroLoja Preco
valorEncomenda enc prods = maybe (totalEncomendaSeguro enc prods) Right (encValorPago enc)
-- Cancela uma encomenda (apenas se ainda nao tiver sido enviada ou cancelada)
cancelarEncomenda :: Encomenda -> Either ErroLoja Encomenda
cancelarEncomenda enc
    | encEstado enc == Enviada   = Left (EstadoInvalido Enviada)
    | encEstado enc == Cancelada = Left (EstadoInvalido Cancelada)
    | otherwise                  = Right (enc { encEstado = Cancelada })


-- ============================================================================
-- Fase 3: Operacoes de alto nivel usadas pela aplicacao
-- ============================================================================

-- Insere um produto novo no catalogo, validando-o e rejeitando ids repetidos
inserirProdutoNovo :: Produto -> [Produto] -> Either ErroLoja [Produto]
inserirProdutoNovo novo prods = do
    p <- validarProduto novo
    case procurarProduto (prodId p) prods of
        Just _  -> Left (ProdutoDuplicado (prodId p))
        Nothing -> Right (prods ++ [p])

-- Repoe stock de um produto existente (a quantidade tem de ser positiva)
reporStock :: ProdutoId -> Quantidade -> [Produto] -> Either ErroLoja [Produto]
reporStock pid qtd prods
    | qtd <= 0  = Left (QuantidadeInvalida qtd)
    | otherwise = do
        _ <- procurarProdutoOuErro pid prods
        return (atualizarStock pid qtd prods)

-- Devolve ao stock as unidades de uma lista de itens (usado ao cancelar encomendas pagas)
devolverStock :: [ItemEncomenda] -> [Produto] -> [Produto]
devolverStock itens prods =
    foldr (\item -> atualizarStock (itemProdId item) (itemQtd item)) prods itens

-- Procura uma encomenda pelo id, com erro explicito se nao existir
procurarEncomenda :: EncomendaId -> [Encomenda] -> Either ErroLoja Encomenda
procurarEncomenda eid encs =
    case filter ((== eid) . encId) encs of
        (e:_) -> Right e
        []    -> Left (EncomendaNaoEncontrada eid)

-- Substitui uma encomenda (identificada pelo id) pela sua versao atualizada
substituirEncomenda :: Encomenda -> [Encomenda] -> [Encomenda]
substituirEncomenda nova =
    map (\e -> if encId e == encId nova then nova else e)

-- Proximo id livre para uma nova encomenda
proximoIdEncomenda :: [Encomenda] -> EncomendaId
proximoIdEncomenda = (+ 1) . foldr (max . encId) 0

-- Cria uma encomenda pendente, validando cliente, itens e existencia dos produtos
criarEncomenda :: EncomendaId -> Nome -> [ItemEncomenda] -> [Produto] -> Either ErroLoja Encomenda
criarEncomenda eid cliente itens prods
    | null cliente = Left NomeVazio
    | otherwise = do
        let enc = Encomenda eid cliente itens Pendente Nothing
        _ <- totalEncomendaSeguro enc prods
        return enc

-- Marca como Enviada uma encomenda que ja esteja Paga
enviarEncomenda :: Encomenda -> Either ErroLoja Encomenda
enviarEncomenda enc
    | encEstado enc == Paga = Right (enc { encEstado = Enviada })
    | otherwise             = Left (EstadoInvalido (encEstado enc))

-- Cancela uma encomenda e, se ja estava Paga, devolve o stock reservado
cancelarEncomendaComStock :: Encomenda -> [Produto] -> Either ErroLoja ([Produto], Encomenda)
cancelarEncomendaComStock enc prods = do
    cancelada <- cancelarEncomenda enc
    let prodsNovos = if encEstado enc == Paga
                        then devolverStock (encItens enc) prods
                        else prods
    return (prodsNovos, cancelada)
