/**
 * Lambda Function: Newsletter Subscribe
 * Handles newsletter subscription requests and stores subscribers in DynamoDB
 */

const { DynamoDBClient } = require('@aws-sdk/client-dynamodb');
const { DynamoDBDocumentClient, PutCommand, GetCommand } = require('@aws-sdk/lib-dynamodb');

// Initialize DynamoDB client
const client = new DynamoDBClient({ region: process.env.AWS_REGION || 'us-east-1' });
const ddbDocClient = DynamoDBDocumentClient.from(client);

// Environment variables
const TABLE_NAME = process.env.SUBSCRIBERS_TABLE_NAME || 'newsletter-subscribers';

exports.handler = async (event) => {
    // CORS headers
    const headers = {
        'Access-Control-Allow-Origin': '*', // Update with your domain in production
        'Access-Control-Allow-Headers': 'Content-Type',
        'Access-Control-Allow-Methods': 'POST, OPTIONS',
        'Content-Type': 'application/json'
    };

    // Handle preflight OPTIONS request
    if (event.requestContext.http.method === 'OPTIONS') {
        return {
            statusCode: 200,
            headers,
            body: ''
        };
    }

    try {
        // Parse request body
        const body = JSON.parse(event.body);
        const { email, name, source } = body;

        // Validate email
        if (!email || !isValidEmail(email)) {
            return {
                statusCode: 400,
                headers,
                body: JSON.stringify({
                    success: false,
                    message: 'Valid email address is required'
                })
            };
        }

        // Normalize email to lowercase
        const normalizedEmail = email.toLowerCase().trim();

        // Check if subscriber already exists
        const existingSubscriber = await getSubscriber(normalizedEmail);

        if (existingSubscriber) {
            // Check if they previously unsubscribed
            if (existingSubscriber.unsubscribed) {
                // Re-subscribe them
                await updateSubscriber(normalizedEmail, name, source);
                return {
                    statusCode: 200,
                    headers,
                    body: JSON.stringify({
                        success: true,
                        message: 'Successfully re-subscribed to the newsletter',
                        resubscribed: true
                    })
                };
            } else {
                return {
                    statusCode: 200,
                    headers,
                    body: JSON.stringify({
                        success: true,
                        message: 'You are already subscribed to the newsletter',
                        alreadySubscribed: true
                    })
                };
            }
        }

        // Create new subscriber record
        const subscriber = {
            email: normalizedEmail,
            name: name || null,
            subscribedAt: new Date().toISOString(),
            source: source || 'website',
            unsubscribed: false,
            unsubscribeToken: generateToken()
        };

        // Save to DynamoDB
        await ddbDocClient.send(new PutCommand({
            TableName: TABLE_NAME,
            Item: subscriber
        }));

        console.log(`New subscriber added: ${normalizedEmail}`);

        return {
            statusCode: 200,
            headers,
            body: JSON.stringify({
                success: true,
                message: 'Successfully subscribed to the newsletter'
            })
        };

    } catch (error) {
        console.error('Error processing subscription:', error);

        return {
            statusCode: 500,
            headers,
            body: JSON.stringify({
                success: false,
                message: 'An error occurred while processing your subscription'
            })
        };
    }
};

// Helper function to validate email format
function isValidEmail(email) {
    const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
    return emailRegex.test(email);
}

// Helper function to get existing subscriber
async function getSubscriber(email) {
    try {
        const result = await ddbDocClient.send(new GetCommand({
            TableName: TABLE_NAME,
            Key: { email }
        }));
        return result.Item;
    } catch (error) {
        console.error('Error fetching subscriber:', error);
        return null;
    }
}

// Helper function to update/re-subscribe existing subscriber
async function updateSubscriber(email, name, source) {
    const subscriber = {
        email,
        name: name || null,
        subscribedAt: new Date().toISOString(),
        source: source || 'website',
        unsubscribed: false,
        resubscribedAt: new Date().toISOString(),
        unsubscribeToken: generateToken()
    };

    await ddbDocClient.send(new PutCommand({
        TableName: TABLE_NAME,
        Item: subscriber
    }));
}

// Helper function to generate unique unsubscribe token
function generateToken() {
    return require('crypto').randomBytes(32).toString('hex');
}
