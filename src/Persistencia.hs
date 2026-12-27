module Persistencia
    ( ficheiroProdutos
    , ficheiroEncomendas
    , ficheiroRelatorio
    , carregarLoja
    , avisosLeitura
    , guardarLoja
    , exportarRelatorio
    ) where

import Control.Exception (IOException, evaluate, try)
import System.IO

import Model
import Parsing
import Relatorios (descreverErroLinha, relatorioCompleto)

-- ============================================================================
-- Unico modulo (alem do Main) que faz IO. Le e escreve texto e delega todo o
-- parsing, validacao e formatacao nas funcoes puras de Parsing e Relatorios.
-- ============================================================================

ficheiroProdutos, ficheiroEncomendas, ficheiroRelatorio :: FilePath -> FilePath
ficheiroProdutos   dir = dir ++ "/produtos.csv"
ficheiroEncomendas dir = dir ++ "/encomendas.csv"
ficheiroRelatorio  dir = dir ++ "/relatorio.txt"

-- Le um ficheiro de texto por completo (leitura estrita, para que o ficheiro
-- fique fechado e possa voltar a ser escrito na mesma execucao).
-- Falhas de IO (ficheiro inexistente, sem permissoes...) sao devolvidas como Left.
lerTexto :: FilePath -> IO (Either String String)
lerTexto caminho = do
    resultado <- try $ withFile caminho ReadMode $ \h -> do
        hSetEncoding h utf8
        conteudo <- hGetContents h
        _ <- evaluate (length conteudo)
        return conteudo
    return (either (Left . mensagemIO caminho) Right resultado)

escreverTexto :: FilePath -> String -> IO (Either String ())
escreverTexto caminho texto = do
    resultado <- try $ withFile caminho WriteMode $ \h -> do
        hSetEncoding h utf8
        hPutStr h texto
    return (either (Left . mensagemIO caminho) Right resultado)

mensagemIO :: FilePath -> IOException -> String
mensagemIO caminho e = "nao foi possivel aceder a " ++ caminho ++ " (" ++ show e ++ ")"

-- Carrega a loja a partir de uma pasta. Devolve a loja e as linhas invalidas
-- que foram rejeitadas, ou um erro se um ficheiro nao abrir.
carregarLoja :: FilePath -> IO (Either String (Loja, Rejeitadas))
carregarLoja dir = do
    txtProds <- lerTexto (ficheiroProdutos dir)
    txtEncs  <- lerTexto (ficheiroEncomendas dir)
    return $ do
        (prods, errosP) <- parseProdutos <$> txtProds
        (encs, errosE)  <- parseEncomendas <$> txtEncs
        return (Loja prods encs, Rejeitadas errosP errosE)

-- Mensagens de aviso para as linhas rejeitadas (funcao pura)
avisosLeitura :: FilePath -> Rejeitadas -> [String]
avisosLeitura dir (Rejeitadas errosP errosE) =
    map (descreverErroLinha (ficheiroProdutos dir)) errosP
    ++ map (descreverErroLinha (ficheiroEncomendas dir)) errosE

-- Grava produtos e encomendas nos ficheiros da pasta, mantendo as linhas rejeitadas
guardarLoja :: FilePath -> Rejeitadas -> Loja -> IO (Either String ())
guardarLoja dir rejeitadas (Loja prods encs) = do
    r1 <- escreverTexto (ficheiroProdutos dir) (produtosParaTexto (rejProdutos rejeitadas) prods)
    r2 <- escreverTexto (ficheiroEncomendas dir) (encomendasParaTexto (rejEncomendas rejeitadas) encs)
    return (r1 >> r2)

-- Grava o relatorio completo em relatorio.txt
exportarRelatorio :: FilePath -> Loja -> IO (Either String ())
exportarRelatorio dir = escreverTexto (ficheiroRelatorio dir) . relatorioCompleto
