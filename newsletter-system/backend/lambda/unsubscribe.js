/**
 * Lambda Function: Newsletter Unsubscribe
 * Handles unsubscribe requests via token or email
 */

const { DynamoDBClient } = require('@aws-sdk/client-dynamodb');
const { DynamoDBDocumentClient, UpdateCommand, ScanCommand } = require('@aws-sdk/lib-dynamodb');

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
        'Access-Control-Allow-Methods': 'POST, GET, OPTIONS',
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
        let email, token;

        // Handle GET request with query parameters (for email links)
        if (event.requestContext.http.method === 'GET') {
            token = event.queryStringParameters?.token;

            if (!token) {
                return generateHTMLResponse(400, 'Invalid unsubscribe link', headers);
            }

            // Find subscriber by token
            email = await findEmailByToken(token);

            if (!email) {
                return generateHTMLResponse(404, 'Unsubscribe link is invalid or expired', headers);
            }
        }
        // Handle POST request with JSON body
        else {
            const body = JSON.parse(event.body);
            email = body.email;
            token = body.token;

            if (!email && !token) {
                return {
                    statusCode: 400,
                    headers,
                    body: JSON.stringify({
                        success: false,
                        message: 'Email or token is required'
                    })
                };
            }

            if (token) {
                email = await findEmailByToken(token);
            }

            if (!email) {
                return {
                    statusCode: 404,
                    headers,
                    body: JSON.stringify({
                        success: false,
                        message: 'Subscriber not found'
                    })
                };
            }
        }

        // Normalize email
        const normalizedEmail = email.toLowerCase().trim();

        // Update subscriber status to unsubscribed
        await ddbDocClient.send(new UpdateCommand({
            TableName: TABLE_NAME,
            Key: { email: normalizedEmail },
            UpdateExpression: 'SET unsubscribed = :true, unsubscribedAt = :timestamp',
            ExpressionAttributeValues: {
                ':true': true,
                ':timestamp': new Date().toISOString()
            }
        }));

        console.log(`Subscriber unsubscribed: ${normalizedEmail}`);

        // Return HTML response for GET requests (user clicked link)
        if (event.requestContext.http.method === 'GET') {
            return generateHTMLResponse(200, 'You have been successfully unsubscribed', headers);
        }

        // Return JSON response for POST requests
        return {
            statusCode: 200,
            headers,
            body: JSON.stringify({
                success: true,
                message: 'Successfully unsubscribed from the newsletter'
            })
        };

    } catch (error) {
        console.error('Error processing unsubscribe:', error);

        if (event.requestContext.http.method === 'GET') {
            return generateHTMLResponse(500, 'An error occurred while processing your request', headers);
        }

        return {
            statusCode: 500,
            headers,
            body: JSON.stringify({
                success: false,
                message: 'An error occurred while processing your unsubscribe request'
            })
        };
    }
};

// Helper function to find email by unsubscribe token
async function findEmailByToken(token) {
    try {
        const result = await ddbDocClient.send(new ScanCommand({
            TableName: TABLE_NAME,
            FilterExpression: 'unsubscribeToken = :token',
            ExpressionAttributeValues: {
                ':token': token
            }
        }));

        if (result.Items && result.Items.length > 0) {
            return result.Items[0].email;
        }
        return null;
    } catch (error) {
        console.error('Error finding subscriber by token:', error);
        return null;
    }
}

// Helper function to generate HTML response
function generateHTMLResponse(statusCode, message, headers) {
    const isSuccess = statusCode === 200;
    const html = `
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Newsletter Unsubscribe</title>
    <style>
        body {
            font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Oxygen, Ubuntu, Cantarell, sans-serif;
            background-color: #f4f4f4;
            display: flex;
            justify-content: center;
            align-items: center;
            min-height: 100vh;
            margin: 0;
            padding: 20px;
        }
        .container {
            background: white;
            padding: 40px;
            border-radius: 8px;
            box-shadow: 0 2px 10px rgba(0, 0, 0, 0.1);
            max-width: 500px;
            text-align: center;
        }
        h1 {
            color: ${isSuccess ? '#27ae60' : '#e74c3c'};
            font-size: 24px;
            margin-bottom: 20px;
        }
        p {
            color: #666;
            line-height: 1.6;
        }
    </style>
</head>
<body>
    <div class="container">
        <h1>${isSuccess ? '✓ Success' : '✗ Error'}</h1>
        <p>${message}</p>
    </div>
</body>
</html>
    `;

    return {
        statusCode,
        headers: {
            ...headers,
            'Content-Type': 'text/html'
        },
        body: html
    };
}
