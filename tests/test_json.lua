local Json = require("net/json")
local T = {}
function T.encode_object_keys_sorted() assert(Json.Encode({ b = 1, a = "x" }) == '{"a":"x","b":1}') end
function T.encode_empty_table_and_empty_array() assert(Json.Encode({}) == "{}" and Json.Encode(Json.Array({})) == "[]") end
function T.encode_numbers() assert(Json.Encode({ 84, 29938826, 1.5, -3 }) == "[84,29938826,1.5,-3]" and Json.Encode(168 / 2) == "84") end
function T.encode_null_false_true() assert(Json.Encode({ Json.null, false, true }) == "[null,false,true]") end
function T.encode_escapes() assert(Json.Encode('a"b\\c\n\1') == '"a\\"b\\\\c\\n\\u0001"') end
function T.encode_nested() assert(Json.Encode({ seats = { "DPS", "Any role" }, world = 84 }) == '{"seats":["DPS","Any role"],"world":84}') end
function T.encode_refuses_what_json_cannot_hold()
    assert(not pcall(Json.Encode, { 1, x = 2 }) and not pcall(Json.Encode, 0 / 0) and not pcall(Json.Encode, 1 / 0) and not pcall(Json.Encode, print))
end
function T.decode_contract_shapes()
    local v = Json.Decode(' {"pack":[{"id":5,"count":1},null],"member":null,"n":-12,"t":true,"s":"a\\"b"} ')
    assert(v.pack[1].id == 5 and v.pack[2] == false and #v.pack == 2 and v.member == nil and v.n == -12 and v.t == true and v.s == 'a"b')
end
function T.decode_unicode() assert(Json.Decode('"\\u00e9\\ud83d\\ude00"') == "\195\169\240\159\152\128") end
function T.decode_bad_input_never_raises()
    for _, text in ipairs({ "", "<html>502</html>", '{"a":', '{"a":1}x', "[1,]", '{"a" 1}', '"abc', "nul", "{1:2}", string.rep("[", 200) }) do
        local ok, v, err = pcall(Json.Decode, text)
        assert(ok and v == nil and type(err) == "string", text)
    end
    local ok, v = pcall(Json.Decode, nil); assert(ok and v == nil)
end
function T.decoded_arrays_stay_arrays() assert(Json.Encode(Json.Decode('{"requirements":[]}')) == '{"requirements":[]}') end
return T
