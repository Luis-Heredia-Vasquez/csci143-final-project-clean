import re
import os

from flask import Flask, render_template, request, send_from_directory, redirect, url_for, session
from flask_sqlalchemy import SQLAlchemy
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError
from markupsafe import Markup, escape
from werkzeug.security import generate_password_hash, check_password_hash
from werkzeug.utils import secure_filename


app = Flask(__name__)
app.config.from_object("project.config.Config")
db = SQLAlchemy(app)


@app.route("/")
def home():
    page = max(request.args.get("page", 1, type=int), 1)
    page_size = 20

    rows = db.session.execute(
        text("""
            SELECT t.id_tweets, t.created_at, t.text AS body,
                   COALESCE(u.screen_name, u.name, 'Unknown user') AS author
            FROM (
                SELECT id_tweets, id_users, created_at, text
                FROM tweets
                ORDER BY created_at DESC NULLS LAST, id_tweets DESC
                LIMIT :limit OFFSET :offset
            ) AS t
            LEFT JOIN LATERAL (
                SELECT screen_name, name
                FROM users
                WHERE id_users = t.id_users
                ORDER BY updated_at DESC NULLS LAST
                LIMIT 1
            ) AS u ON true
            ORDER BY t.created_at DESC NULLS LAST, t.id_tweets DESC
        """),
        {"limit": page_size + 1, "offset": (page - 1) * page_size},
    ).mappings().all()

    return render_template(
        "home.html",
        messages=rows[:page_size],
        page=page,
        has_next=len(rows) > page_size,
    )


@app.route("/static/<path:filename>")
def staticfiles(filename):
    return send_from_directory(app.config["STATIC_FOLDER"], filename)


@app.route("/media/<path:filename>")
def mediafiles(filename):
    return send_from_directory(app.config["MEDIA_FOLDER"], filename)


@app.route("/upload", methods=["GET", "POST"])
def upload_file():
    if request.method == "POST":
        file = request.files["file"]
        filename = secure_filename(file.filename)
        file.save(os.path.join(app.config["MEDIA_FOLDER"], filename))
    return """
    <!doctype html>
    <title>upload new File</title>
    <form action="" method=post enctype=multipart/form-data>
      <p><input type=file name=file><input type=submit value=Upload>
    </form>
    """


@app.route("/create_account", methods=["GET", "POST"])
def create_account():
    if request.method == "GET":
        return render_template("create_account.html")

    login_name = request.form.get("login_name", "").strip()
    password = request.form.get("password", "")
    confirmation = request.form.get("password_confirm", "")

    if not login_name or not password:
        return render_template(
            "create_account.html", error="Enter a username and password."
        ), 400
    if password != confirmation:
        return render_template(
            "create_account.html", error="Passwords do not match."
        ), 400

    try:
        user_id = db.session.execute(
            text("SELECT nextval('final_user_id_seq')")
        ).scalar_one()
        db.session.execute(
            text("""
                INSERT INTO users (id_users, screen_name, name, created_at, updated_at)
                VALUES (:id, :login, :login, now(), now())
            """),
            {"id": user_id, "login": login_name},
        )
        db.session.execute(
            text("""
                INSERT INTO credentials (id_users, login_name, password_hash)
                VALUES (:id, :login, :password_hash)
            """),
            {
                "id": user_id,
                "login": login_name,
                "password_hash": generate_password_hash(password),
            },
        )
        db.session.commit()
    except IntegrityError:
        db.session.rollback()
        return render_template(
            "create_account.html", error="That username already exists."
        ), 409

    session.clear()
    session["user_id"] = user_id
    return redirect(url_for("home"))


@app.route("/login", methods=["GET", "POST"])
def login():
    if request.method == "GET":
        return render_template("login.html")

    login_name = request.form.get("login_name", "").strip()
    password = request.form.get("password", "")
    credential = db.session.execute(
        text("""
            SELECT id_users, password_hash
            FROM credentials
            WHERE login_name = :login_name
        """),
        {"login_name": login_name},
    ).mappings().first()

    if credential is None or not check_password_hash(
        credential["password_hash"], password
    ):
        return render_template(
            "login.html", error="Incorrect username or password."
        ), 401

    session.clear()
    session["user_id"] = credential["id_users"]
    return redirect(url_for("home"))


@app.route("/logout")
def logout():
    session.clear()
    return redirect(url_for("home"))


@app.route("/create_message", methods=["GET", "POST"])
def create_message():
    user_id = session.get("user_id")
    if user_id is None:
        return redirect(url_for("login"))

    if request.method == "GET":
        return render_template("create_message.html")

    body = request.form.get("body", "")
    if not body.strip():
        return render_template(
            "create_message.html", error="Enter a message."
        ), 400

    db.session.execute(
        text("""
            INSERT INTO tweets (id_tweets, id_users, created_at, text)
            VALUES (nextval('final_tweet_id_seq'), :user_id, now(), :body)
        """),
        {"user_id": user_id, "body": body},
    )
    db.session.commit()
    return redirect(url_for("home"))


def highlighted_text(headline):
    parts = headline.split("[[[")
    result = escape(parts[0])
    for part in parts[1:]:
        if "]]]" in part:
            match, rest = part.split("]]]", 1)
            result += Markup("<mark>") + escape(match) + Markup("</mark>")
            result += escape(rest)
        else:
            result += escape("[[[" + part)
    return result


@app.route("/search")
def search():
    query = request.args.get("q", "").strip()
    page = max(request.args.get("page", 1, type=int), 1)
    messages = []
    has_next = False
    suggestion = None

    searchable = False
    if query:
        searchable = db.session.execute(
            text("SELECT numnode(websearch_to_tsquery('english', :query))"),
            {"query": query},
        ).scalar_one() > 0

    if searchable:
        rows = db.session.execute(
            text("""
                WITH search_query AS (
                    SELECT websearch_to_tsquery('english', :query) AS q
                )
                SELECT t.id_tweets, t.created_at,
                       COALESCE(u.screen_name, u.name, 'Unknown user') AS author,
                       ts_headline(
                           'english', COALESCE(t.text, ''), search_query.q,
                           'StartSel=[[[, StopSel=]]], HighlightAll=true'
                       ) AS headline
                FROM search_query
                JOIN LATERAL (
                    SELECT id_tweets, id_users, created_at, text
                    FROM tweets
                    WHERE to_tsvector('english', COALESCE(text, '')) @@ search_query.q
                    ORDER BY to_tsvector('english', COALESCE(text, ''))
                             <=> search_query.q
                    LIMIT :limit OFFSET :offset
                ) AS t ON true
                LEFT JOIN LATERAL (
                    SELECT screen_name, name
                    FROM users
                    WHERE id_users = t.id_users
                    ORDER BY updated_at DESC NULLS LAST
                    LIMIT 1
                ) AS u ON true
                ORDER BY to_tsvector('english', COALESCE(t.text, ''))
                         <=> search_query.q
            """),
            {
                "query": query,
                "limit": 21,
                "offset": (page - 1) * 20,
            },
        ).mappings().all()
        has_next = len(rows) > 20
        messages = [
            dict(row, highlighted=highlighted_text(row["headline"]))
            for row in rows[:20]
        ]

        for match in re.finditer(r"[A-Za-z]{3,}", query):
            word = match.group().lower()
            frequency = db.session.execute(
                text("""
                    SELECT COALESCE(MAX(document_count), 0)
                    FROM search_words
                    WHERE word = :word
                       OR word = ANY(
                           tsvector_to_array(to_tsvector('english', :word))
                       )
                """),
                {"word": word},
            ).scalar_one()
            if frequency == 0 and messages:
                continue
            if frequency >= 1000:
                continue

            db.session.execute(
                text("SELECT set_config('pg_trgm.similarity_threshold', '0.2', true)")
            )
            candidate = db.session.execute(
                text("""
                    SELECT word
                    FROM suggestion_words
                    WHERE word % :word
                      AND word <> :word
                      AND document_count >= greatest(10 * :frequency, 100)
                    ORDER BY similarity(word, :word) DESC,
                             document_count DESC
                    LIMIT 1
                """),
                {"word": word, "frequency": frequency},
            ).scalar_one_or_none()
            if candidate:
                suggestion = (
                    query[:match.start()] + candidate + query[match.end():]
                )
                break

    return render_template(
        "search.html",
        query=query,
        messages=messages,
        page=page,
        has_next=has_next,
        suggestion=suggestion,
    )
