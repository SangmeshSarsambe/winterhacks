// Prints notifications instead of sending them, for running locally.
export async function notify({ to, subject, text }) {
  console.log(`[notify] to ${to.join(', ')}: ${subject}\n${text}`);
}
