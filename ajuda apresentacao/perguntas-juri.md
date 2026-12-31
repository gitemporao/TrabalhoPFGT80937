# Preparação da defesa

Material de estudo. Não faz parte da entrega.

## Demonstração automática

Os comandos de `demo.txt` são executados por ordem. Correr na pasta do projeto, no PowerShell:

```powershell
Get-Content "ajuda apresentacao/demo.txt" | cabal run -v0 loja-online-stock
```

O guião termina com `guardar`, que altera os ficheiros de `data/`. Para repor os originais:

```powershell
git checkout -- data/
```

## Perguntas prováveis do júri

- **Porque `Either` e não exceções?** Os erros ficam no tipo da função, o compilador obriga a tratá-los e
  podem ser comparados nos testes.
- **Onde está o IO?** Apenas em `Persistencia` e `Main`; tudo o resto é puro.
- **Porque `foldr` em `devolverStock`?** Aplica uma transformação por item, partindo da lista inicial.
- **Porque é que a leitura é estrita?** Para fechar o ficheiro antes de o regravar na mesma execução.
- **Como garantem que um ficheiro não introduz dados inválidos?** `parseProduto` reutiliza `validarProduto`.
- **Uma promoção altera vendas passadas?** Não. `processarEncomenda` guarda o total em `encValorPago`.
- **O que acontece se o segundo item de uma encomenda não tiver stock?** `processarItens` (com `foldM`)
  devolve `Left` e a loja original mantém-se.
