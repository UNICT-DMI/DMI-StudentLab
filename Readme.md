# StudentLab

An environment that supports students through multi-format explanations, interactive quizzes, and peer-to-peer challenges.

🌐 [studentlab.net](https://studentlab.net/root/) · 📥 [Download](https://studentlab.net/download/) · 🔒 [Privacy](https://studentlab.net/privacy/)

## 🎯 Primary Objective

Create an inclusive learning ecosystem that adapts to each student’s personal situation, encourages peer collaboration, transparently tracks progress, and gamifies learning through challenges and leaderboards.

## ✨ Main Features

- **Course material** organised by university, department, course, year and subject, also available offline
- **Exercises and review**: quizzes, flashcards, review of weak topics, progress tracking
- **Calendar**: daily and weekly lessons, academic periods, upcoming exam sessions based on the student’s career
- **Dictionary** of topics with definitions, examples and exam questions
- **Community**: moderated questions and answers, study groups, verified teachers and tutors
- **Roles**: student, teacher, tutor and admin, verified before they are granted
- **Themes**: colour themes and study environments

## 🛠️ Technology Stack

* **App:** Flutter 3.38 (multi-platform), local SQLite for offline use
* **Architecture:** MVVM (Model-View-ViewModel)
* **Backend:** Python, FastAPI, SQLAlchemy, Alembic, PostgreSQL
* **Supported Platforms:** Android, Web, Linux (iOS, Windows and macOS planned)

## 👥 Developer Collaboration

### How to Contribute

1. **Report a bug or request a feature**
   * Open an issue
   * Use the predefined templates
   * Provide complete and detailed information
   * To report a security vulnerability, do not open a public issue: write to studentlabdmi@gmail.com

2. **Develop a new feature**
   * Fork the repository
   * Clone it locally
     ```bash
     git clone https://github.com/your-username/DMI-StudentLab.git
     cd DMI-StudentLab
     ```
   * Create a branch for your feature
     ```bash
     git checkout -b feature/feature-name
     ```
   * Install dependencies
     ```bash
     cd fe
     flutter pub get
     ```
   * Develop and test
     ```bash
     flutter analyze
     flutter test
     flutter run
     ```
   * Commit and push
     ```bash
     git add .
     git commit -m "Add [feature name]: [description]"
     git push origin feature/feature-name
     ```
   * Open a pull request towards `main`

3. **Keep the repository clean**: only application code. Never commit `.env` files, keys, build outputs or local tools.

## 🔒 Privacy Policy

StudentLab collects only the data needed to run the service (account, study progress and the content you publish). Data is never sold and you can delete your account at any time.

* [Privacy Policy](https://studentlab.net/privacy/)
* [Terms of Service](https://studentlab.net/termini/)
* [Delete your account](https://studentlab.net/elimina-account/)

## 📬 Contact

studentlabdmi@gmail.com · [Contact form](https://studentlab.net/contatti/)
