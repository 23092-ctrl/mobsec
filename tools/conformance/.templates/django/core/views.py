from django.http import HttpResponse


def home(request):
    return HttpResponse("<h1>demo</h1><p>Bonjour depuis Django.</p>")
