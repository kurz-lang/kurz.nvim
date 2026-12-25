" Colours for Kurz
if exists("b:current_syntax")
  finish
endif

syntax case match
syntax sync minlines=200

syntax match kurzOperator "[-+*/%<>=&|^]\|:=\|::\|=>\|\.\.<\=\|[=!<>]="
syntax match kurzFunctionCall "\<[a-z_]\w*\ze("
syntax match kurzField "\.\@1<=\h\w*\>\ze\s*\%((\)\@!"
syntax match kurzMethod "\.\@1<=\h\w*\ze("
syntax match kurzModel "\<[A-Z]\w*\>"
syntax match kurzConstant "\<[A-Z][A-Z0-9_]\+\>"
syntax match kurzNumber "\<\d[0-9_]*\%(\.\d\+\)\=\>"
syntax match kurzNumber "\<0[xX]\x\+\>"
syntax match kurzFunction "^\s*\zs[a-z_]\w*\ze(.*)\s*\%(:\s*[^=]\+\)\=\s*=\%([=>]\)\@!"

syntax keyword kurzConditional if else elif
syntax keyword kurzRepeat for while break continue
syntax keyword kurzStatement return
syntax keyword kurzException try catch fail
syntax keyword kurzInclude use
syntax keyword kurzWordOperator and or not in is by
syntax keyword kurzBoolean true false
syntax keyword kurzNothing nothing
syntax match kurzSelf "\.\@1<!\<\%(self\|it\)\>\ze\%(\s*:=\|(\)\@!"
syntax match kurzType "\.\@1<!\<\%(int\|float\|bool\|text\)\>\ze\s*\%((\)\@!"
syntax match kurzStructure "^\s*\zs\%(model\|type\)\ze\s\+\h"
syntax match kurzStatement "^\s*\zs\%(keep\ze\s\+\h\|test\ze\s\+\"\)"
syntax match kurzConditional "\%(^\s*\|[=:]\s\)\@<=match\ze\s\+\%(\h\w*\s*:\==\)\@![[:alnum:]_\"(\[]"

syntax match kurzEscape contained "\\."
syntax match kurzWidth contained ":[<>^]\=[-+]\=[0-9.,]*[a-z%]\=\ze}"
syntax cluster kurzCode contains=kurzOperator,kurzFunctionCall,kurzField,kurzMethod,kurzModel,kurzConstant,kurzNumber,kurzConditional,kurzRepeat,kurzException,kurzWordOperator,kurzBoolean,kurzNothing,kurzSelf,kurzType,kurzText
syntax region kurzBraces contained transparent start="{" end="}" contains=@kurzCode,kurzBraces
syntax region kurzInside contained matchgroup=kurzBracket start="{" end="}" contains=@kurzCode,kurzWidth,kurzBraces extend
syntax region kurzText start=+"+ skip=+\\.+ end=+"+ contains=kurzEscape,kurzInside extend
syntax region kurzText start=+"""+ skip=+\\.+ end=+"""+ contains=kurzEscape,kurzInside extend
syntax match kurzComment "#.*$" contains=kurzTodo,@Spell
syntax keyword kurzTodo contained TODO FIXME NOTE

highlight default link kurzOperator Operator
highlight default link kurzFunctionCall Function
highlight default link kurzMethod Function
highlight default link kurzFunction Function
highlight default link kurzField Identifier
highlight default link kurzModel Type
highlight default link kurzConstant Constant
highlight default link kurzNumber Number
highlight default link kurzConditional Conditional
highlight default link kurzRepeat Repeat
highlight default link kurzStatement Statement
highlight default link kurzException Exception
highlight default link kurzInclude Include
highlight default link kurzWordOperator Keyword
highlight default link kurzBoolean Boolean
highlight default link kurzNothing Constant
highlight default link kurzSelf Special
highlight default link kurzType Type
highlight default link kurzStructure Structure
highlight default link kurzEscape SpecialChar
highlight default link kurzWidth SpecialChar
highlight default link kurzBracket Delimiter
highlight default link kurzText String
highlight default link kurzComment Comment
highlight default link kurzTodo Todo

let b:current_syntax = "kurz"
