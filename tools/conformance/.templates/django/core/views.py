from django.http import HttpResponse


def home(request):
    return HttpResponse("<h1>demo</h1><p>Hello from Django.</p>")
