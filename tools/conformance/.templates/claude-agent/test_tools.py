import main


def test_read_file_stays_in_project():
    assert "Erreur" in main.run_tool("read_file", {"path": "../../etc/passwd"})


def test_list_files():
    assert "main.py" in main.run_tool("list_files", {"path": "."})
