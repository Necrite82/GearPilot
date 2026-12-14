local _, GP = ...
-- The English text is the key. Each file in Locales adds the strings of its client language (esES.lua also serves
-- esMX); without a table for the client, or without the key in it, GP.L returns the key itself.
GP.locales = {}
function GP.L(key)
    local strings = GP.locales[GetLocale()]
    return strings and strings[key] or key
end
