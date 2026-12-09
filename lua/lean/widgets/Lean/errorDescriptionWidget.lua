local Element = require('lean.tui').Element

---@alias ErrorDescription { code: string, explanationUrl: string }

---@param _ RenderContext
---@param props ErrorDescription
return function(_, props)
  return Element:new {
    children = {
      Element.plain '\n\nError code: ',
      Element.plain(props.code),
      Element.plain '\n',
      Element.link {
        text = 'View explanation',
        url = props.explanationUrl,
      },
    },
  }
end
