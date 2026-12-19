import { SendEmailCommand, SESv2Client } from '@aws-sdk/client-sesv2';
import { config } from '../config.js';

if (!config.sesFrom) throw new Error('NOTIFY_PROVIDER=ses needs SES_FROM, an address verified in SES');
const client = new SESv2Client({ region: config.awsRegion });

// Emails each contact separately, so one bad address does not stop the others.
export async function notify({ to, subject, text }) {
  const results = await Promise.allSettled(
    to.map((address) =>
      client.send(
        new SendEmailCommand({
          FromEmailAddress: config.sesFrom,
          Destination: { ToAddresses: [address] },
          Content: { Simple: { Subject: { Data: subject }, Body: { Text: { Data: text } } } },
        }),
      ),
    ),
  );
  const failures = results.filter((result) => result.status === 'rejected');
  for (const { reason } of failures) console.error(`[notify] SES: ${reason.message}`);
  if (failures.length === to.length) throw new Error('no email was accepted');
  console.log(`[notify] emailed ${to.length - failures.length} of ${to.length} contacts`);
}
