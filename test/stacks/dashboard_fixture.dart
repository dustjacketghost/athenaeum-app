Map<String, dynamic> dashboardBatch({bool releases = true, int? goal = 60}) => {
      'items': [
        {
          'type': 'reading-streak',
          'failed': false,
          'data': {
            'currentStreak': 23,
            'longestStreak': 41,
            'lastSevenDays': [true, true, true, false, true, true, true],
          },
        },
        {
          'type': 'currently-reading',
          'failed': false,
          'data': {
            'books': [
              {'bookId': 1, 'title': 'Piranesi', 'authors': ['Susanna Clarke'], 'progress': 62.4, 'hasCover': false, 'hasAudio': false},
              {'bookId': 2, 'title': 'Wolf Hall', 'authors': ['Hilary Mantel'], 'progress': 34, 'hasCover': false, 'hasAudio': true},
            ],
          },
        },
        {
          'type': 'reading-goal',
          'failed': false,
          'data': {'goalBooks': goal, 'completedBooks': 51, 'year': 2026},
        },
        {
          'type': 'reading-dna',
          'failed': false,
          'data': {
            'archetype': 'Night Owl Epic Specialist',
            'lengthScore': 82,
            'varietyScore': 35,
            'rhythmScore': 71,
            'timeScore': 88,
            'speedScore': 54,
            'lengthLabel': 'Epic',
            'varietyLabel': 'Focused',
            'rhythmLabel': 'Steady',
            'timeLabel': 'Night owl',
            'speedLabel': 'Moderate',
            'booksAnalyzed': 51,
          },
        },
        {
          'type': 'monthly-challenge',
          'failed': false,
          'data': {
            'challengeType': 'genre-explorer',
            'title': 'Genre Hopper',
            'description': 'Finish books in 3 different genres',
            'progress': 2,
            'target': 3,
            'completed': false,
            'month': 12,
            'year': 2026,
          },
        },
        {
          'type': 'highlight-of-the-day',
          'failed': false,
          'data': {
            'text': 'The Beauty of the House is immeasurable; its Kindness infinite.',
            'note': null,
            'bookTitle': 'Piranesi',
            'bookId': 1,
            'hasCover': false,
            'chapterTitle': 'Part 3',
            'createdAt': '2026-11-01T00:00:00Z',
          },
        },
        {
          'type': 'neglected-gems',
          'failed': false,
          'data': {
            'gems': [
              {'bookId': 4, 'title': 'Jane Eyre', 'hasCover': false, 'rating': 4.6, 'waitingDays': 212, 'genre': 'Classics'},
              {'bookId': 5, 'title': 'Emma', 'hasCover': false, 'rating': 4, 'waitingDays': 90, 'genre': null},
            ],
          },
        },
        {
          'type': 'reading-rhythm',
          'failed': false,
          'data': {
            'days': [
              for (var i = 0; i < 14; i++) {'date': '2026-12-${(i + 1).toString().padLeft(2, '0')}', 'readingSeconds': i % 4 == 3 ? 0 : 600 * (i + 1)},
            ],
            'consistencyPercent': 86,
            'avgSecondsPerDay': 4320,
            'activeDays': 12,
            'totalDays': 14,
          },
        },
        {
          'type': 'diversity-score',
          'failed': false,
          'data': {'score': 64, 'label': 'Well-rounded', 'genreScore': 72, 'authorScore': 80, 'eraScore': 41, 'languageScore': 20, 'booksAnalyzed': 51},
        },
        {
          'type': 'library-overview',
          'failed': false,
          'data': {'totalBooks': 1284, 'totalAuthors': 412, 'totalSeries': 167, 'totalStorageBytes': 341444296704, 'booksAddedThisYear': 96},
        },
        {
          'type': 'year-projection',
          'failed': false,
          'data': {'projectedBooks': 54, 'projectedPages': 18900, 'projectedHours': 402, 'booksCompletedYtd': 51, 'daysRemaining': 20, 'trend': 'up'},
        },
        {
          'type': 'long-wait',
          'failed': false,
          'data': {
            'bookId': 6,
            'title': 'Moby-Dick',
            'hasCover': false,
            'addedAt': '2025-08-01T00:00:00Z',
            'waitingDays': 498,
            'pageCount': 720,
            'genre': 'Classics',
            'fileId': 9,
            'fileFormat': 'epub',
          },
        },
        {
          'type': 'upcoming-releases',
          'failed': false,
          'data': releases
              ? {
                  'date': '2026-12-15',
                  'total': 5,
                  'items': [
                    {'id': 1, 'title': 'Emma Returns', 'authors': ['Jane Austen'], 'seriesName': null, 'seriesIndex': null, 'coverUrl': null, 'formats': ['ebook', 'audiobook'], 'available': false},
                    {'id': 2, 'title': 'Dune Again', 'authors': ['Frank Herbert'], 'seriesName': null, 'seriesIndex': null, 'coverUrl': null, 'formats': ['audiobook'], 'available': true},
                    {'id': 3, 'title': 'The White Whale', 'authors': ['Herman Melville'], 'seriesName': null, 'seriesIndex': null, 'coverUrl': null, 'formats': ['ebook'], 'available': false},
                  ],
                }
              : null,
        },
        {
          'type': 'pick-for-me',
          'failed': false,
          'data': {
            'books': [
              {
                'bookId': 7,
                'title': 'The Final Empire',
                'authors': ['Brandon Sanderson'],
                'hasCover': false,
                'fileId': 11,
                'fileFormat': 'epub',
                'seriesName': 'Mistborn',
                'seriesIndex': '1',
                'reason': 'want-to-read',
                'waitingDays': 40,
                'rating': null,
                'pageCount': 541,
                'secondsTotal': 54000,
                'audioFileId': 13,
                'audioFileFormat': 'm4b',
                'ebookFileId': 11,
                'ebookFileFormat': 'epub',
              },
              {
                'bookId': 8,
                'title': 'The Well of Ascension',
                'authors': ['Brandon Sanderson'],
                'hasCover': false,
                'fileId': 12,
                'fileFormat': 'm4b',
                'seriesName': 'Mistborn',
                'seriesIndex': '2',
                'reason': 'next-in-series',
                'waitingDays': 12,
                'rating': null,
                'pageCount': null,
                'secondsTotal': 3000,
              },
            ],
          },
        },
      ],
    };
