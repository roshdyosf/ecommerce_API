# Multi-Vendor E-Commerce Backend Plan

## 1. Auth & Roles

- **Auth:** `Sanctum` (Token-based).

- **Hierarchy:** `super_admin` (1 only) > `admin` > `shop_manager` > `shop_admin` > `customer`.

- **Rules:**
  - `admin`: full control on `shop_managers`, `shop_admins`, `customers`, `shops`, `shop_requests`, `products`, `orders`, and global `coupons` (blocked from touching `super_admin` or peer `admins`).

  - `shop_manager`: owns 1 shop; full CRUD on his shop's `products`, `variants`, `coupons`, view/update status for his shop's `orders`, manage `shop_admins` under his shop, and only he can delete his shop.

  - `shop_admin`: belongs to 1 shop; full CRUD on the shop's `products`, `variants`, and view/update status for his shop's `orders` (can only edit his own profile data).

  - `customer`: browse, manage `cart` & `wishlist`, submit 1 `shop_request`, checkout via `Stripe` with `coupons`, view own `orders`.

## 2. Core Entities & Schema

### `users`

- `id`, `name`, `email` (unique), `password`

- `role`: enum (`super_admin`, `admin`, `shop_manager`, `shop_admin`, `customer`) default `customer`

- `status`: enum (`active`, `inactive`, `banned`) default `active`

- `shop_id`: nullable foreignId -> `shops.id` (populated only for `shop_admin`)

### `shop_requests`

- `id`, `user_id` (foreignId), `shop_name`, `description`

- `status`: enum (`pending`, `approved`, `rejected`) default `pending`

- _Rule:_ on `approved` -> create `shop` + update `user.role` to `shop_manager`.

### `shops`

- `id`, `manager_id` (foreignId -> `users.id`, unique), `name`, `slug` (unique), `is_active` (boolean default true)

### `categories`

- `id`, `parent_id` (nullable foreignId -> `categories.id`), `name`, `slug` (unique)

### `products`

- `id`, `shop_id` (foreignId), `category_id` (foreignId), `name`, `slug`, `description`, `is_active` (boolean default true)

### `product_variants` (The actual purchasable SKUs)

- `id`, `product_id` (foreignId), `sku` (unique), `price` (decimal 10,2), `stock` (unsignedInteger)

- `attributes`: `json` (e.g., `{"color": "red", "size": "XL"}`)

### `media` (Custom Polymorphic Table for Cloudinary)

- `id`

- `mediable_type`: nullable string (`User`, `Shop`, `Category`, `Product`, `ProductVariant`)

- `mediable_id`: nullable unsignedBigInteger

- `public_id`: string (unique — Cloudinary ID)

- `url`: string (Cloudinary `secure_url`)

- `status`: enum (`pending`, `verified`) default `pending`

- `is_primary`: boolean default false

- `sort_order`: unsignedTinyInteger default 0

### `wishlists`

- `user_id` (foreignId), `product_id` (foreignId) -> composite primary key.

### `cart_items`

- `id`, `user_id` (foreignId), `variant_id` (foreignId), `quantity` (unsignedInteger)

### `coupons`

- `id`, `shop_id` (nullable foreignId -> `shops.id` — `null` = platform-wide coupon)

- `code`: string (unique)

- `type`: enum (`fixed`, `percentage`)

- `value`: decimal (10,2)

- `minimum_price`: decimal (10,2) (>= `value` when `fixed`)

- `usage_limit`: nullable unsignedInteger (global limit)

- `limit_per_user`: unsignedInteger default 1

- `end_date`: dateTime

- `is_active`: boolean default true

### `coupon_user`

- `user_id` (foreignId), `coupon_id` (foreignId), `count` (unsignedInteger default 0) -> composite primary key.

### `orders`

- `id`, `user_id` (foreignId), `shop_id` (foreignId), `coupon_id` (nullable foreignId)

- `order_number` (unique)

- `discount_amount` (decimal 10,2 default 0)

- `total_amount` (decimal 10,2)

- `status`: enum (`pending_payment`, `paid`, `processing`, `shipped`, `delivered`, `cancelled`, `refunded`)

- `stripe_session_id` (nullable, unique), `stripe_payment_intent_id` (nullable)

- `shipping_address`: `json`

### `order_items`

- `id`, `order_id` (foreignId), `variant_id` (foreignId)

- `quantity` (unsignedInteger)

- `unit_price` (decimal 10,2) -> snapshot at purchase time.

### `product_metrics`

- `product_id` (foreignId -> `products.id`, primary key)

- `views_count` (unsignedBigInteger default 0)

- `wishlist_count` (unsignedBigInteger default 0)

- `purchases_count` (unsignedBigInteger default 0)

- `revenue` (decimal 12,2 default 0)

## 3. Core Flows (Stripe, Media & Search)

### A. Stripe Checkout & Inventory Flow

1. **Checkout (`POST /checkout`):**
   - Validate cart stock & optional `coupon_code` (`is_active`, `end_date`, `minimum_price`, `usage_limit`, `limit_per_user`).

   - Split cart by `shop_id` (each shop gets its own `Order` with `pending_payment` status + `order_items` price snapshots + applied `discount_amount`).

   - Create `Stripe Checkout Session` with `order_ids` in `metadata` and return `checkout_url`.

2. **Webhook (`POST /webhooks/stripe`):**
   - Verify `Stripe-Signature`.

   - On `checkout.session.completed`:
     - Run inside `DB::transaction` with `lockForUpdate()` on `product_variants` and `coupons`.

     - Check `order.status !== 'paid'` (Idempotency).

     - Decrement `variant.stock`, increment `coupon_user.count`, update `product_metrics` (`purchases_count`, `revenue`), mark order `paid`, clear user's `cart_items`.

   - On `checkout.session.expired`: mark order `cancelled`.

### B. Cloudinary Direct Upload Flow

1. Frontend requests signed upload params from Backend (`POST /media/sign`) -> Backend creates a `pending` record in `media`.

2. Frontend uploads directly to Cloudinary.

3. Cloudinary `Webhook` (or frontend attach request) sets `status = verified` and links `mediable_type` & `mediable_id`.

4. `MediaObserver` dispatches a `Queue Job` to delete the asset from Cloudinary upon DB deletion + Daily scheduled job purges unattached `pending` records older than 24h.

### C. Typesense Search

- Sync `products` and `shops` via `Laravel Scout` (`ShouldQueue`) for instant typo-tolerant multi-search and faceted filtering.

## 4. Execution Phases

- **Phase 1 (Foundation):** Auth, Roles/Policies (`shop_admin` included), `shop_requests`, `shops`, `categories`, `products`, `product_variants`, and `media` (Cloudinary Direct Upload + Observer).

- **Phase 2 (Customer & Discovery):** `wishlists`, `cart_items`, `product_metrics` (Redis write-behind), and `Typesense` search/filtering.

- **Phase 3 (Coupons, Stripe & Orders):** Coupon validation engine, multi-shop order splitting, `Stripe Checkout`, and `Webhook` handler with `lockForUpdate` + `Idempotency`.

- **Phase 4 (CV Polish):** `Pest` feature tests (webhook idempotency, race-condition stock, coupon limits), `Scramble` OpenAPI docs, `Redis` caching on catalog.
