module Relatorios
    ( -- * Formatacao
      formatarPreco
    , tabelaProdutos
    , linhaEncomenda
    , listaEncomendas
      -- * Relatorio global
    , relatorioCompleto
      -- * Mensagens de erro
    , descreverErro
    , descreverErroParsing
    , descreverErroLinha
    ) where

import Text.Printf (printf)

import Model
import Domain (produtosStockBaixo, totalEncomendaSeguro)
import Stats
import Parsing (itensParaTexto)

-- ============================================================================
-- Todas as funcoes deste modulo sao puras: constroem texto (String) a partir
-- dos dados. Quem decide onde o texto aparece (terminal ou ficheiro) e o Main.
-- ============================================================================

-- Limite usado no relatorio para considerar o stock "baixo"
limiteStockBaixo :: Quantidade
limiteStockBaixo = 2

formatarPreco :: Preco -> String
formatarPreco = printf "%.2f EUR"

-- Acrescenta espacos a direita ate a largura indicada (pelo menos um espaco)
alinhar :: Int -> String -> String
alinhar n s = s ++ replicate (max 1 (n - length s)) ' '

linhaProduto :: Produto -> String
linhaProduto p =
    concat
        [ alinhar 6 (show (prodId p))
        , alinhar 30 (prodNome p)
        , alinhar 13 (show (prodCategoria p))
        , alinhar 14 (formatarPreco (prodPreco p))
        , show (prodStock p)
        ]

tabelaProdutos :: [Produto] -> String
tabelaProdutos [] = "(sem produtos)\n"
tabelaProdutos prods = unlines (cabecalho : map linhaProduto prods)
  where
    cabecalho = concat [alinhar 6 "ID", alinhar 30 "Nome", alinhar 13 "Categoria", alinhar 14 "Preco", "Stock"]

-- Uma encomenda numa linha; o total so aparece se for possivel calcula-lo
linhaEncomenda :: [Produto] -> Encomenda -> String
linhaEncomenda prods e =
    concat
        [ "#", alinhar 5 (show (encId e))
        , alinhar 18 (encCliente e)
        , alinhar 11 (show (encEstado e))
        , alinhar 16 (either (const "total ?") formatarPreco (totalEncomendaSeguro e prods))
        , "[", itensParaTexto (encItens e), "]"
        ]

listaEncomendas :: [Produto] -> [Encomenda] -> String
listaEncomendas _ [] = "(sem encomendas)\n"
listaEncomendas prods encs = unlines (map (linhaEncomenda prods) encs)

-- Relatorio completo da loja, pronto a mostrar ou a gravar em ficheiro
relatorioCompleto :: Loja -> String
relatorioCompleto (Loja prods encs) =
    unlines
        [ "===== RELATORIO DA LOJA ====="
        , ""
        , "--- Inventario ---"
        , tabelaProdutos prods
        , "Produtos registados:   " ++ show (length prods)
        , "Unidades em armazem:   " ++ show (totalUnidadesStock prods)
        , "Valor do inventario:   " ++ formatarPreco (valorTotalInventario prods)
        , ""
        , "--- Resumo por categoria ---"
        , unlines (map linhaCategoria (resumoPorCategoria prods))
        , "--- Stock baixo (<= " ++ show limiteStockBaixo ++ " unidades) ---"
        , tabelaProdutos (produtosStockBaixo limiteStockBaixo prods)
        , "--- Top 3 produtos mais caros ---"
        , unlines (map (\p -> "  " ++ prodNome p ++ " (" ++ formatarPreco (prodPreco p) ++ ")")
                       (topProdutosCaros 3 prods))
        , "--- Encomendas por estado ---"
        , unlines (map linhaEstado [minBound .. maxBound])
        , "Faturacao (pagas + enviadas): " ++ formatarPreco (totalVendasEfetuadas encs prods)
        ]
  where
    linhaCategoria (cat, n, valor) =
        "  " ++ alinhar 13 (show cat) ++ alinhar 4 (show n) ++ "produtos  " ++ formatarPreco valor
    linhaEstado est =
        "  " ++ alinhar 11 (show est) ++ show (length (filter ((== est) . encEstado) encs))


-- ============================================================================
-- Mensagens de erro legiveis para o utilizador
-- ============================================================================

descreverErro :: ErroLoja -> String
descreverErro erro =
    case erro of
        ProdutoNaoEncontrado pid    -> "produto " ++ show pid ++ " nao existe"
        StockInsuficiente pid q d   -> "stock insuficiente do produto " ++ show pid
                                       ++ " (pedido " ++ show q ++ ", disponivel " ++ show d ++ ")"
        QuantidadeInvalida q        -> "quantidade invalida: " ++ show q
        PrecoInvalido p             -> "preco invalido: " ++ show p
        NomeVazio                   -> "o nome nao pode ser vazio"
        EncomendaVazia              -> "a encomenda nao tem itens"
        EstadoInvalido est          -> "operacao nao permitida para encomenda no estado " ++ show est
        ProdutoDuplicado pid        -> "ja existe um produto com o id " ++ show pid
        EncomendaNaoEncontrada eid  -> "encomenda " ++ show eid ++ " nao existe"

descreverErroParsing :: ErroParsing -> String
descreverErroParsing erro =
    case erro of
        NumeroCamposErrado esp enc -> "esperados " ++ show esp ++ " campos separados por ';', encontrados " ++ show enc
        CampoInvalido campo txt    -> "valor invalido no campo " ++ campo ++ ": " ++ show txt
        ValorDesconhecido tipo txt -> "valor desconhecido para " ++ tipo ++ ": " ++ show txt
        DadosInvalidos e           -> descreverErro e
        IdRepetido i               -> "id " ++ show i ++ " repetido (linha ignorada)"

descreverErroLinha :: FilePath -> ErroLinha -> String
descreverErroLinha ficheiro (ErroLinha n e) =
    ficheiro ++ ", linha " ++ show n ++ ": " ++ descreverErroParsing e
