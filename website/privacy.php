<?php
require __DIR__ . '/_inc/layout.php';
page_start(['title' => 'Privacy policy', 'desc' => 'How RevisionDeck collects, uses and protects your information.', 'path' => '/privacy']);
?>
  <div class="page-hero"><div class="wrap"><h1>Privacy policy</h1><p>Last updated: 9 December 2026</p></div></div>
  <article class="doc">
    <p>This policy explains what information the RevisionDeck app and website ("RevisionDeck", "we", "us") collect, why we collect it, and the choices you have. By using RevisionDeck you agree to this policy.</p>

    <h2>1. Information we collect</h2>
    <h3>Account information</h3>
    <ul>
      <li>When you sign in with Google: your name, email address and a unique account ID from Google / Firebase Authentication.</li>
      <li>Profile details you add: exam, target year, city, study level, study time and style, profile photo, and your aspirant profile (branch, attempt, daily hours, preparation stage, strong and weak subjects, goal, preferred language).</li>
    </ul>
    <h3>Content you create</h3>
    <ul>
      <li>Flashcard decks and cards, subject boxes, practice sessions and scores, and scheduled deck settings.</li>
      <li>Messages, photos, polls and stories you post in study groups or direct messages.</li>
      <li>Questions you ask the AI tutor and the answers it gives.</li>
    </ul>
    <h3>Usage and device information</h3>
    <ul>
      <li>Your daily AI usage counts (used to apply plan limits), streaks and last-active time.</li>
      <li>A push notification token so we can send reminders and chat notifications.</li>
    </ul>
    <h3>Messages to us</h3>
    <p>If you use the contact form on this website, we keep your name, email, topic and message so we can reply, plus a one-way hash of your IP address to block spam.</p>
    <h3>Payments</h3>
    <p>If you buy Monthly Standard, payment is handled by Razorpay. We receive the order and payment IDs, amount and status. We never see or store your card, UPI or bank details.</p>

    <h2>2. How we use your information</h2>
    <ul>
      <li>To run the app: sign you in, save your decks and progress, and deliver messages.</li>
      <li>To personalise AI help: your exam, subjects and language are included with your requests so answers and cards fit you.</li>
      <li>To suggest study partners: if your profile is public, other aspirants can find you by exam and see your name, photo, exam and city.</li>
      <li>To send reminders and notifications you've asked for.</li>
      <li>To apply plan limits, process payments and prevent abuse.</li>
      <li>To keep the service secure and fix problems.</li>
    </ul>
    <p>We do not sell your personal information and we do not show third-party ads.</p>

    <h2>3. Services we share data with</h2>
    <p>We use trusted providers to run RevisionDeck. They only receive what they need to provide their service:</p>
    <ul>
      <li><b>Google Firebase</b>: sign-in and push notifications.</li>
      <li><b>Groq</b> and <b>Google Gemini</b>: generate AI answers, flashcards and quizzes from the text you send and your study profile.</li>
      <li><b>Razorpay</b>: payment processing.</li>
      <li><b>ImgBB</b>: hosting of images you upload (photos in chats, profile photos and stories).</li>
      <li><b>Hostinger</b>: hosting of our servers and database.</li>
    </ul>
    <p>We may also disclose information if required by law or to protect the rights and safety of our users.</p>

    <h2>4. What other users can see</h2>
    <ul>
      <li>Members of a study group can see your name, photo and the messages you post in that group.</li>
      <li>People you message can see your name, photo and your messages.</li>
      <li>Public decks and shared subject boxes can be viewed by others. Private decks stay private.</li>
      <li>You can turn off your public profile in Settings → Privacy so you don't appear in partner search.</li>
    </ul>

    <h2>5. Data retention and deletion</h2>
    <p>We keep your information while your account is active. Stories disappear after 24 hours. You can delete decks, cards, AI chats and your own messages in the app at any time.</p>
    <p>To delete your account and the data linked to it, send a request from the <a href="/contact">contact page</a> (topic "Account &amp; sign-in") using the email address you sign in with. We'll complete the request within 30 days, except where we must keep records (for example payment records) by law.</p>

    <h2>6. Security</h2>
    <p>Data is sent over HTTPS and access to our systems is restricted. No system is perfectly secure, so please keep your Google account safe.</p>

    <h2>7. Children</h2>
    <p>RevisionDeck is meant for students preparing for competitive exams. If you are under 18, please use the app with the permission of a parent or guardian.</p>

    <h2>8. Changes to this policy</h2>
    <p>We may update this policy as the app changes. We'll change the "last updated" date above and, for important changes, let you know in the app.</p>

    <h2>9. Contact</h2>
    <p>Questions about privacy? Reach us through the <a href="/contact">contact page</a>.</p>
  </article>
<?php page_end();
