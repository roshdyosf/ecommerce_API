roles:

related entities: "users".
using scantum for auth
"super admin"> "admin"> "shop manager"> "customer"
super admin only one and can do edit, delete, create, active, de active, ban, accept or reject unban any one and any thing.
admin many and can edit, delete, create, active, de active, ban, unban , accept or reject any thing except himself and any other admin.
shop manager many and can do cruds on items that exists only in their shop.
customer many and can request to be a shop manager, add items to the shopping cart or favorites can do order throw WhatsApp only.

product catalog & variants:

related entities: "products", "variants", "users", "shops", "cutomer_variant".

relations:
1.shop manager have one shop , shop belongs to shop manager.
2.shop have many products, products belongs to shop.
3.products have many variants, variants belongs to products.
4.cutomers have many variants, variants belongs to many customers.

entities:

users: "name" string, "email" string -> unique, "rule" enum default customer, "password" string.
enum rules["super_admin" , "admin", "shop_manager", customer"]

shops: "manager_id" foreignId, name
products: "shop_id" foreignId, "name" string,"description" string.

variants:"product_id" foreignId, "parent_id" foreignId on variants, "price" decimal 10,2, "stock" unsignedInteger,"variant_type" enum of variant_type, "value" string,"sku" string
enum variant_type[size, color]
