--!strict
-- Starter fixtures use the same definitions as the live shop.
local Catalog = require("./ItemCatalog")
local order: { string } = {}
for _, id in Catalog.Order do
	if Catalog.get(id).tier == "Base" then
		table.insert(order, id)
	end
end
return table.freeze({ ById = Catalog.ById, Order = table.freeze(order), get = Catalog.get })
