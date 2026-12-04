# API Contract Specification

## Purpose

Defines what the published OpenAPI contract (`openapi/openapi.yaml`) tells the people and AI agents who call the API, so a consumer can authenticate, call each operation correctly, and recover from errors using the contract alone.

## Requirements

### Requirement: Contract Describes the API as Reached Through the Gateway
The contract SHALL describe the API as consumers reach it: through the gateway. Its documented server SHALL be the gateway's address, and its description SHALL state that running the app directly (local development without the gateway) applies no API key, rate limit or caching.

#### Scenario: Documented server is the gateway
- **WHEN** a consumer reads the contract's server list
- **THEN** the only documented server is the gateway's address, not the app's own port

#### Scenario: Direct local access is called out
- **WHEN** a consumer reads the contract's top-level description
- **THEN** it states that running the app without the gateway skips API key checks, rate limiting and caching

### Requirement: Contract Documents API Key Authentication
The contract SHALL declare the API key scheme the gateway enforces — a key sent in a named request header, never in the query string — and SHALL apply it to every asset operation. The health operation SHALL be documented as requiring no authentication.

#### Scenario: Asset operations require the key
- **WHEN** a consumer reads any operation under `/assets` or `/assets/{id}`
- **THEN** the operation declares the API key scheme, which names the request header the key is sent in

#### Scenario: Health operation is open
- **WHEN** a consumer reads `GET /health`
- **THEN** the operation declares that no authentication is required

### Requirement: Contract Documents Gateway Authentication Failures
Every asset operation SHALL document a 401 response for a missing or invalid API key, stating that the gateway returns it before the request reaches the app, and with a body schema matching what the gateway actually returns rather than the platform error envelope.

#### Scenario: 401 is documented with the gateway's body
- **WHEN** a consumer reads the responses of any asset operation
- **THEN** a 401 response is listed, describes a missing or invalid API key, and references a body schema that matches the gateway's actual 401 body

#### Scenario: Documented body matches reality
- **WHEN** a request without an API key is sent to an asset route through the gateway
- **THEN** the response body validates against the 401 schema the contract documents

### Requirement: Contract Documents Rate Limiting and Recovery
Every asset operation SHALL document a 429 response for an exceeded rate limit, with the gateway's actual body schema, the limit (requests per minute, per API key), and recovery guidance: no `Retry-After` header is sent, so a client waits for the next one-minute window before retrying.

#### Scenario: 429 is documented with recovery guidance
- **WHEN** a consumer reads the responses of any asset operation
- **THEN** a 429 response is listed, states the per-key per-minute limit, states that no `Retry-After` header is sent, and tells the client to wait for the next one-minute window

#### Scenario: Documented 429 body matches reality
- **WHEN** a consumer exceeds the rate limit on an asset route through the gateway
- **THEN** the response body validates against the 429 schema the contract documents

### Requirement: Contract Documents Cached Asset Reads
The asset read operations SHALL document that successful responses may be served from the gateway's cache for up to 30 seconds, that a read within that window after a write may not reflect the write, and the `X-Cache-Status` response header that reports cache state.

#### Scenario: Staleness after writes is disclosed
- **WHEN** a consumer reads `GET /assets` or `GET /assets/{id}`
- **THEN** the operation states its own staleness window — `GET /assets` up to 30 seconds after a create or delete may return the pre-write list, `GET /assets/{id}` up to 30 seconds after a delete may still return the deleted asset (a just-created asset is never stale by id, because only `200` responses are cached) — and documents the `X-Cache-Status` header with its possible values

### Requirement: Contract Documents the Correlation Header
The contract SHALL document the `Request-Id` header that the gateway attaches to every response, so a consumer can quote it when reporting a failed request.

#### Scenario: Request-Id is documented
- **WHEN** a consumer reads the contract
- **THEN** it documents that every response through the gateway carries a `Request-Id` header identifying the request

### Requirement: Every Parameter Is Described
Every path and query parameter in the contract SHALL have a description stating its meaning, and its default and allowed range where it has them.

#### Scenario: Pagination parameters state their meaning
- **WHEN** a consumer reads the `page` and `size` parameters of `GET /assets`
- **THEN** `page` is described as zero-based with default 0, and `size` as the number of items per page with default 20 and minimum 1

#### Scenario: Asset id is described
- **WHEN** a consumer reads the `id` path parameter of an asset operation
- **THEN** it is described as the server-assigned identifier returned when the asset was created, to be treated as an opaque string

### Requirement: Contract Documents the Pagination Contract
The list operation SHALL state how a consumer pages through all assets: which response fields describe position and totals, how to tell the last page, and what a page beyond the last returns.

#### Scenario: Consumer can tell when paging is done
- **WHEN** a consumer reads `GET /assets`
- **THEN** it states that the last page is the one where `page` equals `totalPages - 1`, and that requesting a page beyond it returns 200 with an empty `content` array

### Requirement: Operations Carry Examples
Every request body and every documented response with a body SHALL include at least one example, and each example SHALL be valid against its schema.

#### Scenario: Examples are present and valid
- **WHEN** the contract is checked for examples
- **THEN** every request body and every response body has at least one example, and each example validates against the schema it illustrates

### Requirement: Contract Documentation Does Not Change App Behavior
Adding or changing descriptions, examples, servers, security declarations or gateway-originated responses in the contract SHALL NOT change how the app validates requests or what status codes and bodies it returns.

#### Scenario: App responses are unchanged
- **WHEN** the same requests are sent to the app before and after the contract gains its consumer documentation
- **THEN** the app returns the same status codes and response bodies
