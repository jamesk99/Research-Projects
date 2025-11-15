/**
 * Lambda Function: Send Newsletter
 * Sends newsletter emails to all active subscribers via AWS SES
 */

const { DynamoDBClient } = require('@aws-sdk/client-dynamodb');
const { DynamoDBDocumentClient, ScanCommand } = require('@aws-sdk/lib-dynamodb');
const { SESClient, SendEmailCommand } = require('@aws-sdk/client-ses');

// Initialize AWS clients
const dynamoClient = new DynamoDBClient({ region: process.env.AWS_REGION || 'us-east-1' });
const ddbDocClient = DynamoDBDocumentClient.from(dynamoClient);
const sesClient = new SESClient({ region: process.env.AWS_REGION || 'us-east-1' });

// Environment variables
const TABLE_NAME = process.env.SUBSCRIBERS_TABLE_NAME || 'newsletter-subscribers';
const FROM_EMAIL = process.env.FROM_EMAIL; // Must be verified in SES
const UNSUBSCRIBE_BASE_URL = process.env.UNSUBSCRIBE_BASE_URL; // Your Lambda Function URL for unsubscribe

exports.handler = async (event) => {
    try {
        // Validate required environment variables
        if (!FROM_EMAIL) {
            throw new Error('FROM_EMAIL environment variable is not set');
        }

        // Parse newsletter content from event
        const { subject, htmlBody, textBody } = JSON.parse(event.body || event);

        if (!subject || !htmlBody) {
            return {
                statusCode: 400,
                body: JSON.stringify({
                    success: false,
                    message: 'Subject and htmlBody are required'
                })
            };
        }

        // Get all active subscribers
        const subscribers = await getActiveSubscribers();

        if (subscribers.length === 0) {
            return {
                statusCode: 200,
                body: JSON.stringify({
                    success: true,
                    message: 'No active subscribers found',
                    sent: 0,
                    failed: 0
                })
            };
        }

        console.log(`Sending newsletter to ${subscribers.length} subscribers`);

        // Send emails with rate limiting (SES has sending limits)
        const results = await sendEmailsInBatches(subscribers, subject, htmlBody, textBody);

        return {
            statusCode: 200,
            body: JSON.stringify({
                success: true,
                message: 'Newsletter sent successfully',
                sent: results.sent,
                failed: results.failed,
                total: subscribers.length
            })
        };

    } catch (error) {
        console.error('Error sending newsletter:', error);

        return {
            statusCode: 500,
            body: JSON.stringify({
                success: false,
                message: 'An error occurred while sending the newsletter',
                error: error.message
            })
        };
    }
};

// Get all active (non-unsubscribed) subscribers
async function getActiveSubscribers() {
    const subscribers = [];
    let lastEvaluatedKey = null;

    do {
        const params = {
            TableName: TABLE_NAME,
            FilterExpression: 'unsubscribed = :false',
            ExpressionAttributeValues: {
                ':false': false
            }
        };

        if (lastEvaluatedKey) {
            params.ExclusiveStartKey = lastEvaluatedKey;
        }

        const result = await ddbDocClient.send(new ScanCommand(params));

        if (result.Items) {
            subscribers.push(...result.Items);
        }

        lastEvaluatedKey = result.LastEvaluatedKey;

    } while (lastEvaluatedKey);

    return subscribers;
}

// Send emails in batches to respect SES rate limits
async function sendEmailsInBatches(subscribers, subject, htmlBody, textBody) {
    const BATCH_SIZE = 14; // SES default rate limit is 14 emails/second (sandbox)
    const BATCH_DELAY_MS = 1000; // 1 second delay between batches

    let sent = 0;
    let failed = 0;

    for (let i = 0; i < subscribers.length; i += BATCH_SIZE) {
        const batch = subscribers.slice(i, i + BATCH_SIZE);

        // Send emails in parallel within batch
        const promises = batch.map(subscriber =>
            sendEmail(subscriber, subject, htmlBody, textBody)
                .then(() => {
                    sent++;
                    console.log(`Email sent to: ${subscriber.email}`);
                })
                .catch(error => {
                    failed++;
                    console.error(`Failed to send to ${subscriber.email}:`, error.message);
                })
        );

        await Promise.allSettled(promises);

        // Delay between batches (except for the last batch)
        if (i + BATCH_SIZE < subscribers.length) {
            await delay(BATCH_DELAY_MS);
        }
    }

    return { sent, failed };
}

// Send individual email via SES
async function sendEmail(subscriber, subject, htmlBody, textBody) {
    const unsubscribeUrl = UNSUBSCRIBE_BASE_URL
        ? `${UNSUBSCRIBE_BASE_URL}?token=${subscriber.unsubscribeToken}`
        : '';

    // Add unsubscribe link to email body
    const htmlWithUnsubscribe = htmlBody + (unsubscribeUrl
        ? `\n<hr><p style="font-size: 12px; color: #999; text-align: center;">
           <a href="${unsubscribeUrl}">Unsubscribe</a> from this newsletter
           </p>`
        : '');

    const textWithUnsubscribe = (textBody || stripHtml(htmlBody)) + (unsubscribeUrl
        ? `\n\n---\nUnsubscribe: ${unsubscribeUrl}`
        : '');

    const params = {
        Source: FROM_EMAIL,
        Destination: {
            ToAddresses: [subscriber.email]
        },
        Message: {
            Subject: {
                Data: subject,
                Charset: 'UTF-8'
            },
            Body: {
                Html: {
                    Data: htmlWithUnsubscribe,
                    Charset: 'UTF-8'
                },
                Text: {
                    Data: textWithUnsubscribe,
                    Charset: 'UTF-8'
                }
            }
        }
    };

    return sesClient.send(new SendEmailCommand(params));
}

// Helper function to strip HTML tags for plain text
function stripHtml(html) {
    return html.replace(/<[^>]*>/g, '').trim();
}

// Helper function for delay
function delay(ms) {
    return new Promise(resolve => setTimeout(resolve, ms));
}
