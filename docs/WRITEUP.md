# Dhundh Kavach: how we use AWS

## The project in short

In dense fog, drivers cannot see a crash ahead until it is too late, and one crash becomes a pile-up. Dhundh Kavach turns every phone into a warning sensor. When a car brakes hard or crashes, the drivers behind it on the same road, going the same way, get a voice alert and a red or yellow warning up to 2 km before they reach it.

This only works if one server, always online, hears from every car and answers within about a second. That server and everything around it runs on AWS.

## How it fits together

```mermaid
flowchart LR
  app[Phone app] <-->|HTTPS| ec2
  dash[Web dashboard] <-->|HTTPS| ec2
  subgraph AWS
    ec2[EC2<br/>server, dashboard, simulator]
    ddb[(DynamoDB<br/>hazards and trips)]
    ses[SES<br/>SOS email]
    cw[CloudWatch Logs]
    ec2 --> ddb
    ec2 --> ses
    ec2 --> cw
  end
  ses --> contact[Emergency contact]
```

## What happens in a crash

1. Every phone sends its position, speed and heading to the server on **EC2** about once a second.
2. A phone detects a crash and tells the server at once.
3. The server works out which cars are behind it, on the same road and in the same direction, and warns only those.
4. The crash is saved in **DynamoDB**, so cars that arrive later are still warned, even if the server restarts.
5. The phone asks the driver "Are you OK?" for 10 seconds. If nobody answers, the server emails the emergency contacts through **SES**, with the time and a map link.
6. Each step is written to **CloudWatch Logs**.

## The services

| Service | What it does in Dhundh Kavach | Why we chose it |
|---|---|---|
| **Amazon EC2** | Runs the Node.js server, the dashboard and the 20-car simulator on one `t3.micro` with a fixed address and HTTPS | Each phone keeps a live connection open for the whole trip, and the server keeps every car's position in memory to answer quickly. That suits a server that is always on |
| **Amazon DynamoDB** | Two tables: active hazards and planned trips | No database to manage, and we pay per request. Its time-to-live feature deletes old hazards and trips by itself |
| **Amazon SES** | Emails the SOS to each emergency contact | The contact gets a normal email and needs no app, account or subscription |
| **Amazon CloudWatch Logs** | Collects the server, simulator and setup logs, and keeps them for 7 days | We can see what happened in a crash without logging in to the server |
| **AWS CloudFormation** | Creates all of this from one file, [`infra/template.yaml`](../infra/template.yaml) | The whole system can be created, or deleted, with one command |
| **AWS IAM** | Gives the server a role that can use only our two tables, SES sending and our logs, plus remote management | No access keys are stored on the server or in the code |
| **AWS Systems Manager** | Lets us run commands on the server | No SSH port is open. Only HTTPS can reach the server |
| **AWS Budgets** | Emails us when the month's usage passes $2.50 and $5 | No surprise bills |

## Design choices

- **The database never delays a warning.** Warnings are worked out in memory, and saving to DynamoDB happens in the background. If DynamoDB cannot be reached, drivers are still warned. An automated test covers this.
- **The same code runs on a laptop and on AWS.** Settings choose between memory and DynamoDB, and between printing the SOS and sending it with SES. We built and tested locally first, then moved to AWS without changing the core logic.
- **Encrypted.** The firewall allows only HTTPS. [Caddy](https://caddyserver.com) runs on the server with a free Let's Encrypt certificate, so traffic is encrypted all the way to EC2.
- **Private by design.** Live positions and saved data carry a random vehicle ID, never a name or phone number. The driver's name is used only in the SOS email. Contact addresses are not saved in the database.

## Tested on AWS

With the system running in the Sydney region and the cars simulated:

| Test | Result |
|---|---|
| Crash one of 20 cars | The first cars behind turned red on the dashboard in about 1 second |
| Restart the server during a crash | The crash was still there afterwards |
| Send an SOS | SES accepted the email |

## Cost

The `t3.micro` costs $0.0132 an hour in Sydney and its public address $0.005 an hour. With its disk, that is about **$0.46 a day**, paid from the free credits for new AWS accounts. At demo size, the other services cost almost nothing.

## Limits, and what comes next

- **SES:** a new account can email only verified addresses. A real launch needs SES production access and our own domain.
- **Security:** the dashboard has no login. Next: a login for its controls, and our own domain.
- **Scale:** one server handles the demo. For many cities, we would run several servers behind a load balancer and share live positions between them.
- **Distance:** our AWS project was placed in Sydney. A launch in India would use the Mumbai region, for faster warnings.

## AI coding tools used

Claude
