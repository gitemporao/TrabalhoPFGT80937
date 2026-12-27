module Main where

import Control.Monad (unless, when)
import System.Environment (getArgs)
import System.Exit (exitFailure)
import System.IO
import System.Info (os)

import Model
import Comandos
import Persistencia
import Relatorios (descreverErro)

-- ============================================================================
-- Camada de IO: le comandos do terminal, chama o nucleo puro e mostra o
-- resultado. Toda a logica esta em src/ (Comandos, Domain, Parsing, ...).
--
-- Uso:  loja-online-stock [pasta-de-dados]     (por omissao: data)
-- ============================================================================

main :: IO ()
main = do
    hSetBuffering stdout NoBuffering
    configurarTerminal
    args <- getArgs
    let dir = case args of
                  (d : _) -> d
                  []      -> "data"
    resultado <- carregarLoja dir
    case resultado of
        Left erro -> do
            hPutStrLn stderr ("Erro: " ++ erro)
            exitFailure
        Right (loja, rejeitadas) -> do
            putStrLn "=== Loja Online e Gestao de Stock ==="
            putStrLn ("Dados carregados de '" ++ dir ++ "': "
                      ++ show (length (lojaProdutos loja)) ++ " produtos, "
                      ++ show (length (lojaEncomendas loja)) ++ " encomendas.")
            mapM_ (putStrLn . ("Aviso: " ++)) (avisosLeitura dir rejeitadas)
            putStrLn "Escreva 'ajuda' para ver os comandos."
            interativo <- hIsTerminalDevice stdin
            ciclo dir rejeitadas interativo loja loja

-- Define a codificacao do terminal: a do sistema no Windows, UTF-8 nos restantes.
-- Com //TRANSLIT, um caracter invalido e substituido em vez de terminar o programa.
configurarTerminal :: IO ()
configurarTerminal = do
    codificacao <- mkTextEncoding (base ++ "//TRANSLIT")
    mapM_ (`hSetEncoding` codificacao) [stdin, stdout, stderr]
  where
    base = if os == "mingw32" then show localeEncoding else "UTF-8"

-- Ciclo principal. Guarda a ultima versao gravada para detetar alteracoes por guardar.
ciclo :: FilePath -> Rejeitadas -> Bool -> Loja -> Loja -> IO ()
ciclo dir rejeitadas interativo gravada loja = do
    putStr "\nloja> "
    fim <- isEOF
    if fim
        then do
            putStrLn ""
            when (loja /= gravada) (putStrLn "Fim da entrada: alteracoes nao guardadas foram descartadas.")
        else do
            linha <- getLine
            unless interativo (putStrLn linha)   -- eco dos comandos lidos de um ficheiro
            case interpretar linha of
                Left ""   -> continuar loja
                Left erro -> putStrLn ("Erro: " ++ erro) >> continuar loja
                Right pedido -> tratar pedido
  where
    continuar = ciclo dir rejeitadas interativo gravada

    tratar (Executar op) =
        case executar op loja of
            Left erro           -> putStrLn ("Erro: " ++ descreverErro erro) >> continuar loja
            Right (nova, texto) -> putStr (terminarLinha texto) >> continuar nova

    tratar Guardar = do
        r <- guardarLoja dir rejeitadas loja
        case r of
            Left erro -> putStrLn ("Erro: " ++ erro) >> continuar loja
            Right ()  -> putStrLn "Dados guardados." >> ciclo dir rejeitadas interativo loja loja

    tratar ExportarRelatorio = do
        r <- exportarRelatorio dir loja
        putStrLn (either ("Erro: " ++) (const ("Relatorio gravado em " ++ ficheiroRelatorio dir)) r)
        continuar loja

    tratar Sair
        | loja /= gravada = do
            putStrLn "Ha alteracoes por guardar: use 'guardar' e depois 'sair', ou 'sair!' para descartar."
            continuar loja
        | otherwise = putStrLn "Ate breve!"

    tratar SairSemGuardar = putStrLn "Alteracoes descartadas. Ate breve!"

terminarLinha :: String -> String
terminarLinha s
    | null s || last s == '\n' = s
    | otherwise                = s ++ "\n"
