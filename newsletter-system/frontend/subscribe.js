// Configuration - UPDATE THIS WITH YOUR LAMBDA FUNCTION URL
const LAMBDA_SUBSCRIBE_URL = 'YOUR_LAMBDA_FUNCTION_URL_HERE';

// Initialize form handling
document.addEventListener('DOMContentLoaded', function() {
    const form = document.getElementById('newsletter-form');
    const messageDiv = document.getElementById('message');
    const submitBtn = document.getElementById('submit-btn');

    form.addEventListener('submit', async function(e) {
        e.preventDefault();

        const email = document.getElementById('email').value.trim();
        const name = document.getElementById('name').value.trim();

        // Basic email validation
        if (!isValidEmail(email)) {
            showMessage('Please enter a valid email address.', 'error');
            return;
        }

        // Disable submit button and show loading state
        submitBtn.disabled = true;
        submitBtn.textContent = 'Subscribing...';
        messageDiv.textContent = '';
        messageDiv.className = 'message';

        try {
            const response = await fetch(LAMBDA_SUBSCRIBE_URL, {
                method: 'POST',
                headers: {
                    'Content-Type': 'application/json',
                },
                body: JSON.stringify({
                    email: email,
                    name: name || null,
                    subscribedAt: new Date().toISOString(),
                    source: window.location.hostname
                })
            });

            const data = await response.json();

            if (response.ok) {
                showMessage('Successfully subscribed! Thank you for joining our newsletter.', 'success');
                form.reset();
            } else {
                showMessage(data.message || 'Subscription failed. Please try again.', 'error');
            }
        } catch (error) {
            console.error('Subscription error:', error);
            showMessage('Network error. Please check your connection and try again.', 'error');
        } finally {
            // Re-enable submit button
            submitBtn.disabled = false;
            submitBtn.textContent = 'Subscribe';
        }
    });
});

// Email validation helper
function isValidEmail(email) {
    const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
    return emailRegex.test(email);
}

// Message display helper
function showMessage(text, type) {
    const messageDiv = document.getElementById('message');
    messageDiv.textContent = text;
    messageDiv.className = `message ${type}`;
    messageDiv.style.display = 'block';

    // Auto-hide success messages after 5 seconds
    if (type === 'success') {
        setTimeout(() => {
            messageDiv.style.display = 'none';
        }, 5000);
    }
}
