const cg = require("postman-code-generators");
const { Request } = require("postman-collection/lib/collection/request");
globalThis.renderSnippet = function (input) {
  const { language, variant, request, options } = JSON.parse(input);
  let result;
  cg.convert(language, variant, new Request(request), options, (error, code) => {
    if (error) throw new Error(String(error));
    result = code;
  });
  if (!result) throw new Error("No output");
  return encodeURIComponent(result);
};
