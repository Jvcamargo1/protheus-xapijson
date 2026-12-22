# XAPIJSON

Funções AdvPL para APIs REST (`WSRESTFUL`) no TOTVS Protheus que devolvem muitas linhas.

Em vez de montar um `JsonObject` por linha e chamar `ToJson()` no final, o `XAPIJSON` executa a query e escreve o JSON como texto, em blocos de 500 linhas. Isso evita manter em memória a árvore de objetos junto com a string final.

## Funções

| Função | O que faz |
|---|---|
| `U_XAPIJSON(oRest, cQry, cAlias, aMap, cVazio)` | Executa a query e escreve o resultado no response. Retorna `.T.` ou `.F.` |
| `U_XAPIDATA(cData)` | Aceita só vazio ou até 10 caracteres entre dígitos, `-` e `/`, antes de usar a data na query |
| `U_XAPIPAGE(cPage, cPageSize, cOrder, @cErro)` | Monta a paginação (`OFFSET ... FETCH`), com no máximo 5000 linhas por página |

## Instalação

Compile o `XAPIJSON.prw` no seu RPO. Não há outros fontes, campos ou parâmetros a criar.

## Exemplo

O exemplo abaixo é ilustrativo e não foi compilado. Ajuste a query e proteja o serviço com privilégio (cláusula `SECURITY`) antes de usar.

```advpl
#Include "totvs.ch"
#Include "restful.ch"

WSRESTFUL exemplo_produtos DESCRIPTION "Exemplo de uso do XAPIJSON"
    WSDATA page     AS STRING OPTIONAL
    WSDATA pageSize AS STRING OPTIONAL
    WSMETHOD GET DESCRIPTION "Lista produtos" WSSYNTAX "/exemplo_produtos"
END WSRESTFUL

WSMETHOD GET WSRECEIVE page, pageSize WSSERVICE exemplo_produtos

    Local cQry  := ""
    Local cPag  := ""
    Local cErro := ""
    Local aMap  := { {"codigo", "B1_COD", "C"}, {"descricao", "B1_DESC", "U"} }

    cPag := U_XAPIPAGE(Self:page, Self:pageSize, "R_E_C_N_O_", @cErro)
    If !Empty(cErro)
        SetRestFault(400, cErro)
        Return .F.
    EndIf

    cQry := " SELECT B1_COD, B1_DESC, R_E_C_N_O_ FROM " + RetSqlName("SB1")
    cQry += " WHERE B1_FILIAL = '" + xFilial("SB1") + "' AND D_E_L_E_T_ = ' ' "
    cQry += cPag

Return U_XAPIJSON(Self, cQry, GetNextAlias(), aMap)
```

Retorno:

```json
{"Rows":[{"codigo":"000001","descricao":"PRODUTO EXEMPLO"}]}
```

## Tipos do `aMap`

Cada item é `{chave no JSON, campo da query, tipo}`.

| Tipo | Tratamento |
|---|---|
| `C` | `AllTrim`, sem conversão de encoding. Use para códigos |
| `U` | `AllTrim` e conversão de CP-1252 para UTF-8. Use para qualquer texto que possa ter acento |
| `N` | Valor sem tratamento, conforme o tipo (número, lógico, texto) |
| `D` | Data no formato `AAAA-MM-DD` |

## Cuidados e limitações

- A paginação usa a sintaxe do SQL Server (2012 ou superior).
- `cQry` não pode ter `ORDER BY` quando a paginação for usada.
- `cOrder` é concatenado na query: passe um valor fixo, nunca algo vindo da requisição.
- `XAPIDATA` valida apenas datas. Outros parâmetros precisam de validação própria antes de entrar na query.
- Com tipo `D`, uma data vazia não é formatada (retorna o conteúdo como veio).
- Sem linhas, o retorno é `{}`, ou o que for passado em `cVazio`.

## Licença

MIT. Veja o arquivo `LICENSE`.
