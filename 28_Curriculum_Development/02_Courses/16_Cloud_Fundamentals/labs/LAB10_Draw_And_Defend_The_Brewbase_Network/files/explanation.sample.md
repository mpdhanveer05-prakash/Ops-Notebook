# Brewbase production network: path explanations

## Path 1: a customer opens the shop
The browser asks the public DNS zone for shop.brewbase.example and receives the load balancer address. It connects to the public load balancer, which ends TLS and forwards plain HTTP to a healthy web instance in either zone. Only the load balancer and the internet gateway are exposed; the web instances accept traffic from the load balancer only.

## Path 2: web calls the orders API
The web tier opens connections to orders-api on port 3000 in the private app subnets. The app security group allows port 3000 only from the web security group, so no address list has to be kept in step with autoscaling. Replies are automatic because the group is stateful.

## Path 3: the API writes an order to PostgreSQL
orders-api resolves db.prod.internal in the private DNS zone and connects to the primary in the private data subnet on port 5432. The data security group allows 5432 only from the app group. The database has no public address and no route to the internet gateway, and the standby in the other zone receives replication traffic only.

## Path 4: the API stores a receipt in the object store
The API sends the request to a private endpoint inside the VPC, so the traffic never leaves the provider network or crosses the NAT gateway. The endpoint policy and the store policy both restrict access to this application identity, and the store refuses requests that do not arrive through the endpoint.

## Path 5: the API calls an external payment or update service
Private subnets have no public addresses. Outbound requests follow the route table to the NAT gateway, which translates the source address and forwards through the internet gateway. Return traffic comes back the same way. Egress is limited by a rule that allows only the destinations the application needs, and NAT processing costs are watched.

## Path 6: an operator administers a host
Administrators do not use a bastion with a public address. They open an identity-based session through the provider session service, which needs no inbound port; the sessions are logged and tied to a named person.
