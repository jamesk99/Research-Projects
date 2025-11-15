# Newsletter System for S3/CloudFront Websites

A low-cost, serverless newsletter subscription system designed for static websites hosted on AWS S3 with CloudFront distribution.

## Cost Estimate

For typical usage (< 10,000 subscribers, monthly newsletters):
- **Lambda**: ~$0.20/month (1M free requests, then $0.20/1M)
- **Function URLs**: Free
- **DynamoDB**: Free (25GB free tier)
- **SES**: $0.10 per 1,000 emails
- **Total**: **< $2/month** for most use cases

## Architecture

```
┌─────────────┐
│   S3 +      │
│ CloudFront  │
│  (Website)  │
└──────┬──────┘
       │
       │ User subscribes
       ↓
┌─────────────────┐
│  Lambda:        │
│  Subscribe      │◄──── Function URL (Public)
└────────┬────────┘
         │
         ↓
┌─────────────────┐
│   DynamoDB      │
│  (Subscribers)  │
└────────┬────────┘
         │
         ↓
┌─────────────────┐
│  Lambda:        │
│  Send Newsletter│◄──── Manually invoked
└────────┬────────┘
         │
         ↓
┌─────────────────┐
│   AWS SES       │
│  (Email Send)   │
└─────────────────┘
```

## Features

- ✅ Single opt-in subscription (immediate subscription)
- ✅ One-click unsubscribe with secure tokens
- ✅ DynamoDB for subscriber storage
- ✅ AWS SES for email delivery
- ✅ CORS-enabled for cross-origin requests
- ✅ Serverless with Lambda Function URLs
- ✅ No API Gateway needed (cost savings)
- ✅ Responsive HTML form
- ✅ Easy S3/CloudFront integration

## Project Structure

```
newsletter-system/
├── frontend/
│   ├── subscribe-form.html      # HTML form for subscription
│   ├── subscribe.js              # JavaScript for form handling
│   └── styles.css                # Styling for the form
├── backend/
│   ├── lambda/
│   │   ├── subscribe.js          # Handle subscriptions
│   │   ├── unsubscribe.js        # Handle unsubscribes
│   │   └── send-newsletter.js    # Send newsletters via SES
│   └── package.json
├── infrastructure/
│   ├── setup.sh                  # AWS setup script
│   ├── deploy-to-s3.sh          # Deploy frontend to S3
│   └── terraform/
│       └── main.tf               # Terraform configuration
└── README.md
```

## Prerequisites

1. **AWS Account** with appropriate permissions
2. **AWS CLI** installed and configured
3. **Verified SES Email** (or domain) for sending newsletters
4. **Node.js** (v18 or later) for local development

## Quick Start

### Option 1: Automated Setup (Bash Script)

1. **Verify your email in SES**:
   ```bash
   aws ses verify-email-identity --email-address your-email@example.com --region us-east-1

   # Check your inbox and click the verification link
   ```

2. **Run the setup script**:
   ```bash
   cd infrastructure
   chmod +x setup.sh
   ./setup.sh
   ```

3. **Update the frontend**:
   - Copy the Subscribe Function URL from the output
   - Edit `frontend/subscribe.js` and replace `YOUR_LAMBDA_FUNCTION_URL_HERE` with your URL

4. **Deploy frontend to S3**:
   ```bash
   chmod +x deploy-to-s3.sh
   ./deploy-to-s3.sh
   ```

### Option 2: Terraform

1. **Verify your email in SES** (same as above)

2. **Package Lambda functions**:
   ```bash
   cd backend/lambda
   npm install
   zip -r subscribe.zip subscribe.js node_modules/
   zip -r unsubscribe.zip unsubscribe.js node_modules/
   zip -r send-newsletter.zip send-newsletter.js node_modules/
   ```

3. **Deploy with Terraform**:
   ```bash
   cd infrastructure/terraform

   terraform init
   terraform plan -var="from_email=your-email@example.com"
   terraform apply -var="from_email=your-email@example.com"
   ```

4. **Get the Function URLs**:
   ```bash
   terraform output subscribe_url
   ```

5. **Update frontend and deploy** (same as Option 1, steps 3-4)

## Frontend Integration

### Standalone Page

Upload `subscribe-form.html` to your S3 bucket as a standalone subscription page.

### Embed in Existing Page

Add this HTML to your existing page:

```html
<!-- Newsletter Subscription Form -->
<div class="newsletter-container">
    <h2>Subscribe to Our Newsletter</h2>
    <p>Get the latest updates delivered to your inbox.</p>

    <form id="newsletter-form">
        <div class="form-group">
            <input type="email" id="email" name="email" placeholder="Enter your email" required>
        </div>
        <div class="form-group">
            <input type="text" id="name" name="name" placeholder="Your name (optional)">
        </div>
        <button type="submit" id="submit-btn">Subscribe</button>
        <div id="message" class="message"></div>
    </form>
</div>

<link rel="stylesheet" href="styles.css">
<script src="subscribe.js"></script>
```

### Custom Styling

The form is fully customizable. Edit `styles.css` to match your brand colors and design.

## Sending Newsletters

### Manual Invocation (AWS Console)

1. Go to AWS Lambda Console
2. Open the `newsletter-send` function
3. Click "Test" and create a test event:

```json
{
  "subject": "Your Newsletter Title",
  "htmlBody": "<h1>Welcome!</h1><p>This is your newsletter content...</p>",
  "textBody": "Welcome! This is your newsletter content..."
}
```

4. Click "Invoke"

### AWS CLI

```bash
aws lambda invoke \
  --function-name newsletter-send \
  --payload '{"subject":"Your Newsletter Title","htmlBody":"<h1>Welcome!</h1><p>Content here</p>","textBody":"Welcome! Content here"}' \
  response.json

cat response.json
```

### Programmatic (SDK)

```javascript
const { LambdaClient, InvokeCommand } = require('@aws-sdk/client-lambda');

const client = new LambdaClient({ region: 'us-east-1' });

const params = {
  FunctionName: 'newsletter-send',
  Payload: JSON.stringify({
    subject: 'Your Newsletter Title',
    htmlBody: '<h1>Welcome!</h1><p>Your content...</p>',
    textBody: 'Welcome! Your content...'
  })
};

await client.send(new InvokeCommand(params));
```

## Managing Subscribers

### View All Subscribers

```bash
aws dynamodb scan --table-name newsletter-subscribers
```

### View Active Subscribers Only

```bash
aws dynamodb scan \
  --table-name newsletter-subscribers \
  --filter-expression "unsubscribed = :false" \
  --expression-attribute-values '{":false":{"BOOL":false}}'
```

### Export to CSV

```bash
aws dynamodb scan --table-name newsletter-subscribers \
  --output json | jq -r '.Items[] | [.email.S, .name.S // "", .subscribedAt.S] | @csv' > subscribers.csv
```

### Manually Remove a Subscriber

```bash
aws dynamodb delete-item \
  --table-name newsletter-subscribers \
  --key '{"email":{"S":"user@example.com"}}'
```

## Security Best Practices

1. **CORS Configuration**: Update the Lambda functions to restrict origins to your domain:
   ```javascript
   'Access-Control-Allow-Origin': 'https://yourdomain.com'
   ```

2. **Rate Limiting**: Consider adding AWS WAF to your CloudFront distribution to prevent abuse

3. **SES Sandbox**: New AWS accounts start in SES sandbox mode (limited to 200 emails/day). Request production access through AWS Console.

4. **HTTPS Only**: Ensure your CloudFront distribution enforces HTTPS

5. **Email Validation**: The system validates email format, but consider adding additional checks

## Monitoring

### CloudWatch Logs

Lambda functions automatically log to CloudWatch:

```bash
# View subscribe function logs
aws logs tail /aws/lambda/newsletter-subscribe --follow

# View send function logs
aws logs tail /aws/lambda/newsletter-send --follow
```

### CloudWatch Metrics

Monitor these key metrics in CloudWatch:
- Lambda invocations
- Lambda errors
- DynamoDB read/write capacity
- SES bounce/complaint rates

### Set Up Alarms

```bash
# Alert on Lambda errors
aws cloudwatch put-metric-alarm \
  --alarm-name newsletter-subscribe-errors \
  --metric-name Errors \
  --namespace AWS/Lambda \
  --statistic Sum \
  --period 300 \
  --evaluation-periods 1 \
  --threshold 5 \
  --comparison-operator GreaterThanThreshold \
  --dimensions Name=FunctionName,Value=newsletter-subscribe
```

## Troubleshooting

### Issue: "Email address not verified"

**Solution**: Verify your FROM_EMAIL in AWS SES:
```bash
aws ses verify-email-identity --email-address your-email@example.com
```

### Issue: "Unable to send email - daily sending quota exceeded"

**Solution**: Your account is in SES sandbox mode. Request production access in AWS Console under SES > Account Dashboard.

### Issue: CORS errors in browser

**Solution**: Ensure your Lambda function has proper CORS headers and the Function URL CORS config matches your domain.

### Issue: Subscribers not being saved

**Solution**: Check Lambda execution role has DynamoDB permissions and the table name is correct.

## Upgrading

### Update Lambda Functions

1. Edit the function code
2. Package and deploy:
   ```bash
   cd backend/lambda
   zip -r subscribe.zip subscribe.js node_modules/

   aws lambda update-function-code \
     --function-name newsletter-subscribe \
     --zip-file fileb://subscribe.zip
   ```

### Update Frontend

1. Edit `subscribe.js` or `styles.css`
2. Deploy to S3:
   ```bash
   cd infrastructure
   ./deploy-to-s3.sh
   ```

## Cleanup

To remove all resources:

### Using Bash Script

```bash
# Delete Lambda functions
aws lambda delete-function --function-name newsletter-subscribe
aws lambda delete-function --function-name newsletter-unsubscribe
aws lambda delete-function --function-name newsletter-send

# Delete DynamoDB table
aws dynamodb delete-table --table-name newsletter-subscribers

# Delete IAM role and policy
aws iam delete-role-policy --role-name newsletter-lambda-role --policy-name newsletter-lambda-policy
aws iam delete-role --role-name newsletter-lambda-role
```

### Using Terraform

```bash
cd infrastructure/terraform
terraform destroy -var="from_email=your-email@example.com"
```

## License

MIT License - feel free to use and modify for your projects.

## Support

For issues or questions:
1. Check AWS CloudWatch Logs for Lambda execution errors
2. Verify all environment variables are set correctly
3. Ensure SES email is verified and account is out of sandbox mode
4. Check IAM permissions for Lambda execution role

## Roadmap

Future enhancements:
- [ ] Admin dashboard for managing subscribers
- [ ] Scheduled newsletter sending
- [ ] Email templates
- [ ] Analytics and open tracking
- [ ] A/B testing capabilities
- [ ] Subscriber segmentation

---

Built with ❤️ for low-cost newsletter management on AWS
