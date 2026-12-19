import os, unittest, tempfile, io
from pathlib import Path
from datetime import datetime
from fastapi.testclient import TestClient
from PIL import Image
from unittest.mock import patch
import app

class Pilot(unittest.TestCase):
    def setUp(self):
        self.env=patch.dict(os.environ,{"NOW_DEMO":"1","NOW_REVIEW_KEY":"pilot-review"})
        self.env.start()
        self.temp=tempfile.TemporaryDirectory()
        app.engine=app.make_engine("sqlite:///"+self.temp.name+"/demo.sqlite")
        self.ts=int(datetime.fromisoformat("2026-12-14T16:00:00+09:00").timestamp())
        self.clock=patch.object(app,"now",side_effect=lambda:self.ts)
        self.clock.start()
        self.api=TestClient(app.app).__enter__()
        self.sample=(Path(__file__).parent.parent/"poc/assets/surf.webp").read_bytes()

    def tearDown(self):
        self.api.__exit__(None,None,None)
        self.temp.cleanup()
        self.clock.stop()
        self.env.stop()

    def req(self,path,method="GET",user="jiwoo",status=200,**kwargs):
        headers=({"X-Review-Key":"pilot-review"} if user=="review" else
                 {"Authorization":"Bearer demo-"+user})
        r=self.api.request(method,path,headers=headers,**kwargs)
        self.assertEqual(r.status_code,status,(path,r.text[:120] if r.status_code!=status else ""))
        return r.json() if "json" in r.headers["content-type"] else r.content

    def capture(self,u="yoon",cid="first",image=None,status=200,**extra):
        return self.req("/photos","POST",u,status,files={"image":("test.webp",image or self.sample)},
                        data=dict(capture_id=cid,**extra))
    def approve(self,pid,topic="sea",score=.92,status=200,rev=1,decision="approve"):
        return self.req(f"/review/{pid}","POST","review",status,json={
          "revision":rev,"decision":decision,"topic":topic,"confidence":score})
    def trio(self):
        for name in ("yoon","dohyun","haeun"):
            self.approve(self.capture(name)["id"])
        self.ts+=1800

    def test_delay_and_access(self):
        self.capture()
        self.req("/photos/1/image",status=404)
        self.req("/photos/1","DELETE",status=404)
        self.req("/review/1","POST",json={"revision":1,"decision":"approve"},status=422)
        self.approve(1)
        self.ts+=1799
        self.assertEqual(self.req("/explore"),[])
        self.req("/photos/1/image",status=404)
        self.ts+=1
        self.assertEqual(len(self.req("/explore")),1)
        self.assertEqual(self.req("/pods"),[])
        self.assertIsNone(self.req("/photos/1")["pod"])
        self.assertEqual(self.req("/photos/1/image")[:2],b"\xff\xd8")
        self.req("/explore",user="bad",status=401)

    def test_distinct_and_removal(self):
        self.trio()
        self.approve(self.capture(cid="second")["id"])
        self.ts+=1800
        group=self.req("/pods")[0]
        self.assertEqual((group["people"],group["count"]),(3,4))
        self.assertEqual(len(self.req("/discover")["pods"]),1)
        key=self.req("/photos/1")["pod"]
        self.assertEqual(self.req(key)["topic"],"sea")
        self.req("/photos/2","DELETE","dohyun")
        self.req("/photos/2","DELETE","dohyun")
        self.req(key,status=404)
        self.req("/photos/2/image",user="dohyun",status=404)
        self.assertEqual(len(self.req("/explore?topic=sea")),3)
        self.assertEqual(self.req("/pods"),[])

    def test_no_auto_approval(self):
        self.capture()
        self.ts+=86400
        self.assertEqual(self.req("/explore"),[])
        self.approve(1,decision="hold")
        self.req("/photos/1",status=404)
        self.req("/photos/1","DELETE","yoon")
        self.approve(1,status=409)
        self.capture(status=409)

    def test_retry_and_version(self):
        self.assertEqual(self.capture(),self.capture())
        self.capture(image=b"error",status=422)
        self.capture(image=(Path(__file__).parent.parent/"poc/assets/now.webp").read_bytes(),status=409)
        self.approve(1)
        self.req("/photos/1","PATCH","yoon",json={"revision":1,"caption":"파도","tags":"#커피"})
        self.approve(1,status=409)
        self.approve(1,rev=2,score=.79)
        self.ts+=1800
        self.assertIsNone(self.req("/photos/1")["topic"])
        self.assertEqual(self.req("/explore?topic=coffee"),[])
        self.assertEqual(len(self.req("/search?q=파도")["photos"]),1)

    def test_kst_and_archive(self):
        self.ts=int(datetime.fromisoformat("2026-12-14T23:55:00+09:00").timestamp())
        self.trio()
        self.assertEqual(self.req("/pods"),[])
        self.assertTrue(self.req("/memories",user="yoon")["pods"][0]["archived"])
        self.assertEqual(self.req("/pods/2026-12-14/sea")["count"],3)

    def test_social_and_blocks(self):
        self.req("/me/follows/2","PUT")
        self.req("/me/follows/2","PATCH",json={"favorite":True})
        self.trio()
        self.assertEqual(len(self.req("/feed")),1)
        self.assertEqual(len(self.req("/feed?tab=recommended")),2)
        alert=self.req("/notifications")[0]
        self.req("/notifications/"+str(alert["id"]),"PATCH")
        self.assertTrue(self.req("/notifications")[0]["seen"])
        for _ in range(2):
            self.req("/photos/1/like","PUT")
            self.req("/photos/1/save","PUT")
        self.assertEqual(self.req("/photos/1")["likes"],1)
        self.req("/photos/1/comments","POST",json={"body":"  "},status=422)
        self.req("/photos/1/comments","POST",json={"body":"좋아요"})
        self.assertEqual(len(self.req("/photos/1/comments")),1)
        self.req("/me/blocks/2","PUT")
        for endpoint in ("/me/follows","/me/saved","/notifications","/pods"):
            self.assertEqual(self.req(endpoint),[])
        self.req("/photos/1/image",status=404)
        self.req("/users/1",user="yoon",status=404)
        self.req("/me/blocks/2","DELETE")
        self.assertEqual(self.req("/feed"),[])
        self.assertEqual(len(self.req("/pods")),1)

    def test_report(self):
        self.trio()
        for _ in range(2):
            self.req("/photos/1/reports","POST",json={"reason":"privacy"})
        self.req("/photos/1",status=404)
        self.assertEqual(self.req("/search?q=바다")["pods"],[])
        self.assertEqual(len(self.req("/pods",user="dohyun")),1)
    def test_exif_removed(self):
        raw=io.BytesIO()
        img=Image.new("RGB",(32,32))
        exif=Image.Exif()
        exif[270]="private text"
        img.save(raw,"JPEG",exif=exif)
        self.capture(image=raw.getvalue())
        clean=self.req("/photos/1/image",user="yoon")
        self.assertNotIn(b"private text",clean)
        self.assertFalse(Image.open(io.BytesIO(clean)).getexif())

    def test_preferences_and_schedules(self):
        def setting(mode,status=200):
            return self.req('/me/publication','PUT','yoon',status,json={'timing':mode})
        self.assertEqual(self.req('/me/publication',user='yoon')['timing'],'30m')
        setting('15m',422)
        for index,(mode,delay) in enumerate([('10m',600),('30m',1800),('1h',3600),('immediate',0)]):
            setting(mode)
            item=self.capture(cid=str(index))
            self.assertEqual(item['eligible'],self.ts+delay)
            setting('manual')
            self.assertEqual(self.capture(cid=str(index))['timing'],mode)
            self.assertEqual(self.req('/me/publication')['timing'],'30m')
            self.assertEqual(self.req('/me/photos?waiting=true'),[])
            self.assertEqual(self.req('/me/photos?waiting=true',user='yoon')[0]['id'],item['id'])
            self.approve(item['id'])
            if delay:
                self.ts+=delay-1
                self.assertEqual(len(self.req('/explore')),index)
                self.ts+=1
            self.assertEqual(len(self.req('/explore')),index+1)
            self.assertEqual(self.req('/me/photos?waiting=true',user='yoon'),[])

    def test_pause_and_manual(self):
        for mode in ('manual','10m'):
            row=self.capture(cid=mode,timing=mode)
            path=f"/photos/{row['id']}/publication"
            self.approve(row['id'])
            self.req(path,'POST',status=404,json={'action':'publish','revision':1})
            self.req(path,'POST','yoon',409,json={'action':'publish','revision':2})
            if mode=='10m':
                row=self.req(path,'POST','yoon',json={'action':'hold','revision':1})
                self.assertEqual(row['timing'],'paused')
            self.assertIsNone(row['eligible'])
            self.ts+=7200
            self.assertEqual(self.req('/jobs/publish','POST','review')['published'],0)
            self.req(f"/photos/{row['id']}",status=404)
            self.assertEqual(self.req(path,'POST','yoon',json={'action':'publish','revision':1})['status'],'public')
            self.req(path,'POST','yoon',409,json={'action':'hold','revision':1})

    def test_release_needs_approval(self):
        self.capture(timing="manual")
        path='/photos/1/publication'
        def change(action):
            return self.req(path,'POST','yoon',json={'action':action,'revision':1})
        self.assertEqual(change('publish')['status'],'pending')
        self.approve(1,decision='hold')
        self.assertEqual(change('publish')['status'],'held')
        self.assertEqual(self.req('/explore'),[])
        change('hold')
        self.assertEqual(self.approve(1)['status'],'approved')
        self.assertEqual(self.req('/explore'),[])
        self.req('/photos/1','DELETE','yoon')
        self.req(path,'POST','yoon',409,json={'action':'publish','revision':1})
        item=self.capture(cid='early',timing='1h')
        self.approve(item['id'])
        self.assertEqual(self.req('/photos/2/publication','POST','yoon',
                        json={'action':'publish','revision':1})['published'],self.ts)

if __name__=="__main__":
    unittest.main()

