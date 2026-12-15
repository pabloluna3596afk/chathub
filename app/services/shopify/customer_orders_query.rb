module Shopify::CustomerOrdersQuery
  ITEM_FIELDS = <<~GRAPHQL.freeze
    fragment PurchasedItem on LineItem {
      id title variantTitle quantity
      originalUnitPriceSet { shopMoney { amount currencyCode } }
      image { url(transform: { maxWidth: 96, maxHeight: 96 }) }
    }
  GRAPHQL
  QUERY = <<~GRAPHQL.freeze
    query CustomerOrders($customerQuery: String!, $orderLimit: Int!, $after: String) {
      customers(first: 2, query: $customerQuery) {
        nodes {
          id displayName email phone
          orders(first: $orderLimit, after: $after, sortKey: CREATED_AT, reverse: true) {
            pageInfo { hasNextPage endCursor }
            nodes {
              legacyResourceId name email createdAt displayFinancialStatus displayFulfillmentStatus
              lineItems(first: 15) {
                pageInfo { hasNextPage endCursor }
                nodes { ...PurchasedItem }
              }
              totalPriceSet { shopMoney { amount currencyCode } }
              fulfillments(first: 5) {
                id
                status
                trackingInfo(first: 5) {
                  company
                  number
                  url
                }
              }
            }
          }
        }
      }
    }
    #{ITEM_FIELDS}
  GRAPHQL
  ITEMS_QUERY = <<~GRAPHQL.freeze
    query OrderItems($orderId: ID!, $after: String!) {
      order(id: $orderId) {
        lineItems(first: 100, after: $after) {
          pageInfo { hasNextPage endCursor }
          nodes { ...PurchasedItem }
        }
      }
    }
    #{ITEM_FIELDS}
  GRAPHQL
  CUSTOMER_QUERY = <<~GRAPHQL.freeze
    query ContactCustomers($customerQuery: String!) {
      customers(first: 2, query: $customerQuery) {
        nodes { id displayName email phone }
      }
    }
  GRAPHQL
end
